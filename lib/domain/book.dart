/// Everything the app keeps: the currency, the item list, the check in
/// progress, and the finished checks — and every rule about how they change.
library;

import 'credit_check.dart';
import 'model.dart';
import 'spot_count.dart';

/// Tag on the stored document, so a later format can migrate instead of
/// guessing.
const String formatTag = 'shrink-check-v1';

/// One spot check. While [finishedAt] is null it is the draft and can be
/// edited; once finished it is never changed again.
class Check {
  const Check({
    required this.id,
    required this.createdAt,
    required this.currency,
    required this.lines,
    this.entries = const [],
    this.windowDays = 0,
    this.countStartedAt,
    this.finishedAt,
  });

  final String id;
  final DateTime createdAt;
  final Currency currency;
  final List<CountLine> lines;
  final List<CreditEntry> entries;

  /// How many days apart a credit-book line and its cash-book partner may be.
  final int windowDays;
  final DateTime? countStartedAt;
  final DateTime? finishedAt;

  SpotResult get spot => SpotResult.of(lines);
  CreditResult get credit => reconcile(entries, windowDays: windowDays);
  CountLine? line(String itemId) => lines.where((l) => l.itemId == itemId).firstOrNull;

  Check copyWith({
    List<CountLine>? lines,
    List<CreditEntry>? entries,
    int? windowDays,
    DateTime? countStartedAt,
    DateTime? finishedAt,
  }) => Check(
    id: id,
    createdAt: createdAt,
    currency: currency,
    lines: lines ?? this.lines,
    entries: entries ?? this.entries,
    windowDays: windowDays ?? this.windowDays,
    countStartedAt: countStartedAt ?? this.countStartedAt,
    finishedAt: finishedAt ?? this.finishedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'createdAt': createdAt.toIso8601String(),
    'currency': currency.code,
    'lines': [for (final l in lines) l.toJson()],
    'entries': [for (final e in entries) e.toJson()],
    'windowDays': windowDays,
    'countStartedAt': countStartedAt?.toIso8601String(),
    'finishedAt': finishedAt?.toIso8601String(),
  };

  static Check fromJson(Object? j) {
    final m = asMap(j, 'check');
    return Check(
      id: asString(m['id'], 'check id'),
      createdAt: asTime(m['createdAt'], 'check created'),
      currency: Currency.fromCode(m['currency']) ?? (throw FormatException('unknown currency ${m['currency']}')),
      lines: [for (final l in asList(m['lines'], 'lines')) CountLine.fromJson(l)],
      entries: [for (final e in asList(m['entries'], 'entries')) CreditEntry.fromJson(e)],
      windowDays: asInt(m['windowDays'], 'window', min: 0, max: 7),
      countStartedAt: asTimeOrNull(m['countStartedAt'], 'count started'),
      finishedAt: asTimeOrNull(m['finishedAt'], 'finished'),
    );
  }
}

/// A change that was refused, or that had a side effect the owner must hear
/// about.
class Outcome {
  const Outcome(this.data, [this.message]);
  final AppData data;
  final String? message;
}

class AppData {
  const AppData({this.currency, this.items = const [], this.draft, this.finished = const []});

  static const AppData empty = AppData();

  /// Null until chosen. Fixed once the first item exists, so ₹500 can never
  /// silently become ₱500.
  final Currency? currency;
  final List<Item> items;
  final Check? draft;

  /// Finished checks, oldest first. Append-only.
  final List<Check> finished;

  AppData _with({
    Currency? currency,
    List<Item>? items,
    Check? draft,
    bool clearDraft = false,
    List<Check>? finished,
  }) => AppData(
    currency: currency ?? this.currency,
    items: items ?? this.items,
    draft: clearDraft ? null : (draft ?? this.draft),
    finished: finished ?? this.finished,
  );

  Item? item(String id) => items.where((i) => i.id == id).firstOrNull;

  /// Existing items whose names look like [name] (same once case, spaces and
  /// punctuation are ignored, or one or two letters apart).
  List<Item> lookAlikes(String name, {String? exceptId}) {
    final k = normaliseName(name);
    return items
        .where((i) => i.id != exceptId && (normaliseName(i.name) == k || looksAlike(normaliseName(i.name), k)))
        .toList();
  }

  Outcome setCurrency(Currency c) {
    if (items.isNotEmpty && c != currency) {
      return Outcome(this, 'The currency cannot change once items have costs in ${currency?.code}.');
    }
    return Outcome(_with(currency: c));
  }

  Outcome addItem(String id, String name, Unit unit, int costMinor) {
    final n = name.trim();
    if (currency == null) return Outcome(this, 'Choose the currency first.');
    if (n.isEmpty) return Outcome(this, 'Give the item a name.');
    if (costMinor <= 0) return Outcome(this, 'Enter the cost price of one ${unit.code}; it cannot be zero.');
    final same = items.where((i) => normaliseName(i.name) == normaliseName(n)).firstOrNull;
    if (same != null) return Outcome(this, '"${same.name}" is already in the list. One item, one line.');
    final it = Item(id: id, name: n, unit: unit, costMinor: costMinor);
    final d = draft;
    return Outcome(
      _with(
        items: [...items, it],
        draft: d?.copyWith(lines: [...d.lines, _lineFor(it)]),
      ),
    );
  }

  static CountLine _lineFor(Item it) => CountLine(itemId: it.id, name: it.name, unit: it.unit, costMinor: it.costMinor);

  /// Changes an item. A change of unit clears that item's figures in the
  /// check in progress, because "12" pieces is not "12" kg.
  Outcome editItem(String id, String name, Unit unit, int costMinor) {
    final old = item(id);
    final n = name.trim();
    if (old == null) return Outcome(this, 'That item is no longer in the list.');
    if (n.isEmpty) return Outcome(this, 'Give the item a name.');
    if (costMinor <= 0) return Outcome(this, 'Enter the cost price of one ${unit.code}; it cannot be zero.');
    final same = items.where((i) => i.id != id && normaliseName(i.name) == normaliseName(n)).firstOrNull;
    if (same != null) return Outcome(this, '"${same.name}" is already in the list. One item, one line.');
    final it = Item(id: id, name: n, unit: unit, costMinor: costMinor);
    final d = draft;
    String? note;
    Check? nd;
    if (d != null) {
      final l = d.line(id);
      final hadFigures = l != null && (l.bookMilli != null || l.countedMilli != null || l.soldSinceMilli != null);
      if (unit != old.unit && hadFigures) {
        note =
            'The unit changed, so the book figure and count for "$n" in this check were cleared. Enter them again in ${unit.label}.';
      }
      nd = d.copyWith(
        lines: [
          for (final x in d.lines)
            if (x.itemId != id)
              x
            else if (unit != old.unit)
              CountLine(itemId: id, name: n, unit: unit, costMinor: costMinor, selected: x.selected)
            else
              CountLine(
                itemId: id,
                name: n,
                unit: unit,
                costMinor: costMinor,
                bookMilli: x.bookMilli,
                soldSinceMilli: x.soldSinceMilli,
                countedMilli: x.countedMilli,
                selected: x.selected,
                bookChangedAfterCount: x.bookChangedAfterCount,
              ),
        ],
      );
    }
    return Outcome(_with(items: [for (final i in items) i.id == id ? it : i], draft: nd), note);
  }

  /// Removes an item. If the check in progress had figures for it, they go
  /// too, and the owner is told, so a total does not change without a word.
  Outcome removeItem(String id) {
    final d = draft;
    final l = d?.line(id);
    final had = l != null && (l.bookMilli != null || l.countedMilli != null || l.soldSinceMilli != null);
    return Outcome(
      _with(
        items: items.where((i) => i.id != id).toList(),
        draft: d?.copyWith(lines: d.lines.where((l) => l.itemId != id).toList()),
      ),
      had ? '"${l.name}" was removed, with its book figure and count in the check in progress.' : null,
    );
  }

  Outcome startCheck(String id, DateTime now) {
    if (draft != null) return Outcome(this, 'A check is already in progress.');
    if (currency == null || items.isEmpty) return Outcome(this, 'Add the items you stock first.');
    return Outcome(
      _with(
        draft: Check(id: id, createdAt: now, currency: currency!, lines: [for (final i in items) _lineFor(i)]),
      ),
    );
  }

  Outcome _line(String itemId, CountLine Function(CountLine) f) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    if (d.line(itemId) == null) return Outcome(this, 'That item is not in this check.');
    return Outcome(_with(draft: d.copyWith(lines: [for (final l in d.lines) l.itemId == itemId ? f(l) : l])));
  }

  static CountLine _set(
    CountLine l, {
    int? Function()? book,
    int? Function()? sold,
    int? Function()? counted,
    bool? selected,
    bool? changed,
  }) => CountLine(
    itemId: l.itemId,
    name: l.name,
    unit: l.unit,
    costMinor: l.costMinor,
    bookMilli: book != null ? book() : l.bookMilli,
    soldSinceMilli: sold != null ? sold() : l.soldSinceMilli,
    countedMilli: counted != null ? counted() : l.countedMilli,
    selected: selected ?? l.selected,
    bookChangedAfterCount: changed ?? l.bookChangedAfterCount,
  );

  /// Sets the book figure. Once the count has started, a change is kept but
  /// marked on the result: a book adjusted to fit the count is the oldest
  /// way to hide a shortage.
  Outcome setBook(String itemId, int? milli) => _line(itemId, (l) {
    final changed = l.bookChangedAfterCount || (draft!.countStartedAt != null && l.bookMilli != milli);
    return _set(l, book: () => milli, changed: changed);
  });

  /// Deselecting clears the item's count, so a number typed for an item no
  /// longer in the check cannot come back later.
  Outcome setSelected(String itemId, bool on) => _line(
    itemId,
    (l) => on ? _set(l, selected: true) : _set(l, selected: false, counted: () => null, sold: () => null),
  );

  Outcome setCounted(String itemId, int? milli) => _line(itemId, (l) => _set(l, counted: () => milli));
  Outcome setSoldSince(String itemId, int? milli) => _line(itemId, (l) => _set(l, sold: () => milli));

  /// Selects exactly the [n] items with the highest book value. It refuses,
  /// naming them, rather than drop items that already have a count typed in:
  /// deselecting clears a count, and a counted shortage must not vanish.
  Outcome pickTop(int n) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    final pick = topByBookValue(d.lines, n).toSet();
    final counted = [
      for (final l in d.lines)
        if (l.selected && !pick.contains(l.itemId) && (l.countedMilli != null || l.soldSinceMilli != null))
          '"${l.name}"',
    ];
    if (counted.isNotEmpty) {
      return Outcome(
        this,
        'Not re-picked: ${counted.join(', ')} already ${counted.length == 1 ? 'has a count' : 'have counts'} typed in '
        'and would drop out of the top $n. Untick ${counted.length == 1 ? 'it' : 'them'} yourself if you mean to.',
      );
    }
    var data = this;
    for (final l in d.lines) {
      if (l.selected != pick.contains(l.itemId)) data = data.setSelected(l.itemId, pick.contains(l.itemId)).data;
    }
    final ranked = d.lines.where((l) => l.bookMilli != null).length;
    return Outcome(
      data,
      ranked < n
          ? 'Only $ranked item${ranked == 1 ? ' has' : 's have'} a book figure, so only $ranked can be picked.'
          : null,
    );
  }

  Outcome startCount(DateTime now) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    if (!d.lines.any((l) => l.selected)) return Outcome(this, 'Choose at least one item to count.');
    if (d.countStartedAt != null) return Outcome(this);
    return Outcome(_with(draft: d.copyWith(countStartedAt: now)));
  }

  Outcome addEntry(CreditEntry e) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    if (e.customer.trim().isEmpty) return Outcome(this, 'Write the customer’s name as it appears in the record.');
    if (e.amountMinor <= 0) return Outcome(this, 'Enter the amount.');
    return Outcome(_with(draft: d.copyWith(entries: [...d.entries, e])));
  }

  Outcome removeEntry(String id) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    return Outcome(_with(draft: d.copyWith(entries: d.entries.where((e) => e.id != id).toList())));
  }

  Outcome setWindow(int days) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    if (days < 0 || days > 7) return Outcome(this, 'Allow 0 to 7 days.');
    return Outcome(_with(draft: d.copyWith(windowDays: days)));
  }

  /// Files the check. From here it is read-only: a mistake is put right by
  /// running a new check, never by editing this one.
  Outcome finish(DateTime now) {
    final d = draft;
    if (d == null) return Outcome(this, 'No check in progress.');
    if (d.spot.judgedCount == 0 && d.entries.isEmpty) {
      return Outcome(this, 'Count at least one item with a book figure, or enter credit lines, before finishing.');
    }
    return Outcome(
      _with(
        clearDraft: true,
        finished: [
          ...finished,
          d.copyWith(finishedAt: now),
        ],
      ),
    );
  }

  Outcome discardDraft() => Outcome(_with(clearDraft: true));

  Map<String, Object?> toJson() => {
    'format': formatTag,
    'currency': currency?.code,
    'items': [for (final i in items) i.toJson()],
    'draft': draft?.toJson(),
    'finished': [for (final c in finished) c.toJson()],
  };

  /// Reads the stored document. Throws [FormatException] on anything that is
  /// not exactly a document this version wrote.
  static AppData fromJson(Object? j) {
    final m = asMap(j, 'saved data');
    if (m['format'] != formatTag) throw FormatException('not a $formatTag document (format: ${m['format']})');
    final cur = m['currency'];
    return AppData(
      currency: cur == null ? null : (Currency.fromCode(cur) ?? (throw FormatException('unknown currency $cur'))),
      items: [for (final i in asList(m['items'], 'items')) Item.fromJson(i)],
      draft: m['draft'] == null ? null : Check.fromJson(m['draft']),
      finished: [for (final c in asList(m['finished'], 'finished')) Check.fromJson(c)],
    );
  }
}
