/// Credit entries against cash: every line in the credit book (khata /
/// listahan) should have a partner in the bills-and-cash record, and the
/// other way round. A line with no partner is where money or goods can leave
/// without trace.
library;

import 'model.dart';

/// Which record a line was copied from.
enum Side {
  creditBook('credit', 'Credit book (khata / listahan)'),
  cashBook('cash', 'Bills & cash book');

  const Side(this.code, this.label);
  final String code;
  final String label;
  Side get other => this == creditBook ? cashBook : creditBook;
  static Side? fromCode(Object? c) => values.where((v) => v.code == c).firstOrNull;
}

/// What the line records.
enum Kind {
  creditSale('sale', 'Goods given on credit'),
  repayment('repay', 'Credit paid back');

  const Kind(this.code, this.label);
  final String code;
  final String label;
  static Kind? fromCode(Object? c) => values.where((v) => v.code == c).firstOrNull;
}

/// Reads `YYYY-MM-DD` strictly: `2026-02-30` is refused, not rolled over.
DateTime? parseDay(String s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s.trim());
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final t = DateTime.utc(y, mo, d);
  return (t.year == y && t.month == mo && t.day == d) ? t : null;
}

String formatDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// One line copied from either record.
class CreditEntry {
  const CreditEntry({
    required this.id,
    required this.side,
    required this.kind,
    required this.day,
    required this.customer,
    required this.amountMinor,
  });

  final String id;
  final Side side;
  final Kind kind;

  /// The date written in the record (the owner's say-so), as UTC midnight.
  final DateTime day;
  final String customer;
  final int amountMinor;

  String get key => normaliseName(customer);

  Map<String, Object?> toJson() => {
    'id': id,
    'side': side.code,
    'kind': kind.code,
    'day': formatDay(day),
    'customer': customer,
    'amountMinor': amountMinor,
  };

  static CreditEntry fromJson(Object? j) {
    final m = asMap(j, 'credit entry');
    return CreditEntry(
      id: asString(m['id'], 'entry id'),
      side: Side.fromCode(m['side']) ?? (throw FormatException('unknown side ${m['side']}')),
      kind: Kind.fromCode(m['kind']) ?? (throw FormatException('unknown kind ${m['kind']}')),
      day: parseDay(asString(m['day'], 'entry date')) ?? (throw const FormatException('bad entry date')),
      customer: asString(m['customer'], 'customer'),
      amountMinor: asInt(m['amountMinor'], 'entry amount', min: 1, max: maxCostMinor),
    );
  }
}

/// The plain-language meaning of a line with no partner.
String unmatchedMeaning(CreditEntry e) => switch ((e.side, e.kind)) {
  (Side.creditBook, Kind.repayment) =>
    'Marked repaid in the credit book, but no money for it in the cash book. Ask where the money went.',
  (Side.cashBook, Kind.repayment) =>
    'Money taken in against credit, but not taken off the customer in the credit book. They may be asked to pay twice, or the credit book is incomplete.',
  (Side.cashBook, Kind.creditSale) =>
    'Billed on credit, but not written in the credit book. Nobody will ever collect it.',
  (Side.creditBook, Kind.creditSale) =>
    'Credit written in the credit book with no bill behind it. The goods may have left unbilled.',
};

/// A near-partner for an unmatched line, shown beside it and never matched
/// automatically.
class LookAlike {
  const LookAlike(this.entry, this.why);
  final CreditEntry entry;
  final String why;
}

class Unmatched {
  const Unmatched(this.entry, this.lookAlikes);
  final CreditEntry entry;
  final List<LookAlike> lookAlikes;
  String get meaning => unmatchedMeaning(entry);
}

class CreditResult {
  const CreditResult(this.matched, this.unmatched, this.windowDays, this.entryCount);

  /// Pairs (credit-book line, cash-book line).
  final List<(CreditEntry, CreditEntry)> matched;
  final List<Unmatched> unmatched;
  final int windowDays;
  final int entryCount;

  bool get notDone => entryCount == 0;

  /// Total of the unmatched lines of one side and kind.
  int total(Side s, Kind k) =>
      unmatched.where((u) => u.entry.side == s && u.entry.kind == k).fold(0, (a, u) => a + u.entry.amountMinor);

  String headline() {
    if (notDone) return 'Credit check not done: no credit entries were entered.';
    final sides = {for (final u in unmatched) u.entry.side};
    final onlyOne = matched.isEmpty && sides.length == 1;
    if (unmatched.isEmpty) {
      return 'All ${matched.length} pair${matched.length == 1 ? '' : 's'} entered have a partner on the other side. '
          'Only the lines entered were checked.';
    }
    return '${unmatched.length} line${unmatched.length == 1 ? ' has' : 's have'} no partner on the other side.'
        '${onlyOne ? ' Only one side was entered, so every line is unmatched: copy the other record in too.' : ''}';
  }
}

/// Pairs credit-book lines with cash-book lines.
///
/// A pair needs the same kind, the same customer (ignoring case, spaces and
/// punctuation), the same amount to the paise, and dates no more than
/// [windowDays] apart. Each line is used at most once, so one cash receipt
/// cannot cover two repayments. Within a customer and amount, lines are
/// paired in date order, earliest first — which pairs as many as possible.
CreditResult reconcile(List<CreditEntry> entries, {int windowDays = 0}) {
  final groups = <String, List<CreditEntry>>{};
  for (final e in entries) {
    groups.putIfAbsent('${e.kind.code}|${e.key}|${e.amountMinor}', () => []).add(e);
  }
  final matched = <(CreditEntry, CreditEntry)>[];
  final left = <CreditEntry>[];
  int byDay(CreditEntry a, CreditEntry b) {
    final c = a.day.compareTo(b.day);
    return c != 0 ? c : a.id.compareTo(b.id);
  }

  for (final g in groups.values) {
    final a = g.where((e) => e.side == Side.creditBook).toList()..sort(byDay);
    final b = g.where((e) => e.side == Side.cashBook).toList()..sort(byDay);
    var i = 0, j = 0;
    while (i < a.length && j < b.length) {
      final gap = a[i].day.difference(b[j].day).inDays;
      if (gap.abs() <= windowDays) {
        matched.add((a[i++], b[j++]));
      } else if (gap < 0) {
        left.add(a[i++]);
      } else {
        left.add(b[j++]);
      }
    }
    left
      ..addAll(a.skip(i))
      ..addAll(b.skip(j));
  }
  left.sort(byDay);
  final unmatched = [
    for (final e in left)
      Unmatched(
        e,
        [
          for (final o in left)
            if (o.side != e.side && o.kind == e.kind)
              if (_why(e, o, windowDays) case final why?) LookAlike(o, why),
        ].take(3).toList(),
      ),
  ];
  return CreditResult(matched, unmatched, windowDays, entries.length);
}

String? _why(CreditEntry e, CreditEntry o, int w) {
  final gap = e.day.difference(o.day).inDays.abs();
  final sameName = e.key == o.key;
  final sameAmount = e.amountMinor == o.amountMinor;
  if (sameName && sameAmount) return 'same customer and amount, but $gap day${gap == 1 ? '' : 's'} apart';
  if (gap > w + 3) return null;
  if (sameName) return 'same customer, different amount';
  if (sameAmount && looksAlike(e.key, o.key)) return 'same amount, name spelt differently ("${o.customer}")';
  return null;
}
