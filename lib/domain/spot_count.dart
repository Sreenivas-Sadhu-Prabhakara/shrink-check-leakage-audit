/// The spot count: pick the items holding the most stock value, count them
/// blind, and compare each count with what the books say should be there.
library;

import 'model.dart';
import 'numbers.dart';

/// One item as it stands in one check: what the books say, what was sold
/// since the book figure was read, and what was counted.
///
/// [name], [unit] and [costMinor] are a copy taken from the item list. In a
/// finished check that copy is what the result is read against, so changing
/// an item's cost later cannot rewrite an old check.
class CountLine {
  const CountLine({
    required this.itemId,
    required this.name,
    required this.unit,
    required this.costMinor,
    this.bookMilli,
    this.soldSinceMilli,
    this.countedMilli,
    this.selected = false,
    this.bookChangedAfterCount = false,
  });

  final String itemId;
  final String name;
  final Unit unit;
  final int costMinor;

  /// Stock on hand per the books, in thousandths of a unit. Null = not entered.
  final int? bookMilli;

  /// Sold (net of anything received) after the book figure was read and
  /// before the count. Null is read as none.
  final int? soldSinceMilli;

  /// Counted on the shelf. Null = not counted, which is never zero.
  final int? countedMilli;

  /// Chosen for counting in this check.
  final bool selected;

  /// The book figure was edited after the count had started.
  final bool bookChangedAfterCount;

  int? get bookValueMinor => bookMilli == null ? null : mulDivRound(bookMilli!, costMinor, 1000);

  Map<String, Object?> toJson() => {
    'itemId': itemId,
    'name': name,
    'unit': unit.code,
    'costMinor': costMinor,
    'bookMilli': bookMilli,
    'soldSinceMilli': soldSinceMilli,
    'countedMilli': countedMilli,
    'selected': selected,
    'bookChangedAfterCount': bookChangedAfterCount,
  };

  static CountLine fromJson(Object? j) {
    final m = asMap(j, 'count line');
    return CountLine(
      itemId: asString(m['itemId'], 'line item id'),
      name: asString(m['name'], 'line name'),
      unit: Unit.fromCode(m['unit']) ?? (throw FormatException('unknown unit ${m['unit']}')),
      costMinor: asInt(m['costMinor'], 'line cost', min: 1, max: maxCostMinor),
      bookMilli: asIntOrNull(m['bookMilli'], 'book quantity'),
      soldSinceMilli: asIntOrNull(m['soldSinceMilli'], 'sold since'),
      countedMilli: asIntOrNull(m['countedMilli'], 'counted quantity'),
      selected: asBool(m['selected'], 'selected'),
      bookChangedAfterCount: asBool(m['bookChangedAfterCount'], 'book changed flag'),
    );
  }
}

/// The ids of the [n] lines with the highest book value (book quantity × unit
/// cost). Lines with no book figure cannot be ranked and are never picked.
/// Ties go to the name, so the pick is the same every time.
List<String> topByBookValue(List<CountLine> lines, int n) {
  final ranked = lines.where((l) => l.bookMilli != null).toList()
    ..sort((a, b) {
      final c = b.bookValueMinor!.compareTo(a.bookValueMinor!);
      return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
  return ranked.take(n < 0 ? 0 : n).map((l) => l.itemId).toList();
}

/// What one counted line came to.
enum LineStatus { shortage, surplus, match, notCounted, cannotJudge }

class LineResult {
  const LineResult(this.line, this.status, {this.expectedMilli, this.varianceMilli, this.valueMinor, this.reason});

  final CountLine line;
  final LineStatus status;

  /// Book − sold since. What should be on the shelf.
  final int? expectedMilli;

  /// Counted − expected. Negative is a shortage.
  final int? varianceMilli;

  /// [varianceMilli] × unit cost, rounded half away from zero to a whole
  /// minor unit.
  final int? valueMinor;

  /// Why a line could not be judged.
  final String? reason;

  /// A real difference in quantity whose value rounds to nothing.
  bool get roundsToZero => (varianceMilli ?? 0) != 0 && valueMinor == 0;
}

/// Compares one selected line. Unselected lines are not part of the count.
LineResult judge(CountLine l) {
  if (l.countedMilli == null) return LineResult(l, LineStatus.notCounted);
  if (l.bookMilli == null) {
    return LineResult(
      l,
      LineStatus.cannotJudge,
      reason: 'No book figure was entered, so there is nothing to compare the count with.',
    );
  }
  final expected = l.bookMilli! - (l.soldSinceMilli ?? 0);
  if (expected < 0) {
    return LineResult(
      l,
      LineStatus.cannotJudge,
      expectedMilli: expected,
      reason:
          'More was sold since the book figure than the book figure itself. One of the two is wrong; fix it before reading this line.',
    );
  }
  final variance = l.countedMilli! - expected;
  final value = mulDivRound(variance, l.costMinor, 1000);
  final status = variance < 0 ? LineStatus.shortage : (variance > 0 ? LineStatus.surplus : LineStatus.match);
  return LineResult(l, status, expectedMilli: expected, varianceMilli: variance, valueMinor: value);
}

/// The whole spot count, read the way it must be read: shortages and
/// surpluses kept apart, and the share of stock that was never looked at
/// stated next to every total.
class SpotResult {
  SpotResult._(
    this.results,
    this.shortageMinor,
    this.surplusMinor,
    this.countedBookMinor,
    this.totalBookMinor,
    this.noBookFigure,
    this.uncountedWithBook,
  );

  factory SpotResult.of(List<CountLine> lines) {
    final results = lines.where((l) => l.selected).map(judge).toList()
      ..sort((a, b) {
        final c = (a.valueMinor ?? 0).compareTo(b.valueMinor ?? 0); // biggest shortage first
        return c != 0 ? c : a.line.name.toLowerCase().compareTo(b.line.name.toLowerCase());
      });
    var shortage = 0, surplus = 0, counted = 0, total = 0;
    for (final r in results) {
      final v = r.valueMinor ?? 0;
      if (r.status == LineStatus.shortage) shortage += v;
      if (r.status == LineStatus.surplus) surplus += v;
      if (r.expectedMilli != null && r.status != LineStatus.cannotJudge) counted += r.line.bookValueMinor!;
    }
    for (final l in lines) {
      total += l.bookValueMinor ?? 0;
    }
    final judgedIds = {
      for (final r in results)
        if (r.status != LineStatus.notCounted && r.status != LineStatus.cannotJudge) r.line.itemId,
    };
    return SpotResult._(
      results,
      shortage,
      surplus,
      counted,
      total,
      lines.where((l) => l.bookMilli == null).map((l) => l.name).toList(),
      lines.where((l) => l.bookMilli != null && !judgedIds.contains(l.itemId)).length,
    );
  }

  /// Every selected line, biggest shortage first.
  final List<LineResult> results;

  /// Sum of shortage values (zero or negative).
  final int shortageMinor;

  /// Sum of surplus values (zero or positive). Never netted off a shortage.
  final int surplusMinor;

  /// Book value of the lines actually counted and judged.
  final int countedBookMinor;

  /// Book value of every item that has a book figure.
  final int totalBookMinor;

  /// Items left with no book figure: not ranked, not in the coverage.
  final List<String> noBookFigure;

  /// Items with a book figure that were not counted and judged.
  final int uncountedWithBook;

  Iterable<LineResult> withStatus(LineStatus s) => results.where((r) => r.status == s);
  int get judgedCount => results.where((r) => r.varianceMilli != null).length;

  /// Share of book value counted, in basis points (10000 = 100%), rounded
  /// down. Null when no book value was entered at all.
  int? get coverageBp => totalBookMinor == 0 ? null : shareBp(countedBookMinor, totalBookMinor);

  /// The one-line answer. It never says "no leakage": only what was found in
  /// what was counted.
  String headline(Currency c) {
    if (judgedCount == 0) return 'Nothing counted and compared yet.';
    final shortItems = withStatus(LineStatus.shortage).length;
    if (shortItems == 0) {
      return 'No shortage in the $judgedCount item${judgedCount == 1 ? '' : 's'} counted.';
    }
    return 'Short by ${c.format(-shortageMinor)} at cost, on $shortItems of the $judgedCount item${judgedCount == 1 ? '' : 's'} counted.';
  }

  /// What the headline does not cover. Always shown beside it.
  String coverageNote(Currency c) {
    final bp = coverageBp;
    final share = bp == null ? 'an unknown share' : '${formatFixed(bp, 2, Grouping.western, trim: true)}%';
    final parts = <String>[
      'The items counted hold $share of the book stock value entered '
          '(${c.format(countedBookMinor)} of ${c.format(totalBookMinor)}).',
      if (uncountedWithBook > 0)
        '$uncountedWithBook item${uncountedWithBook == 1 ? '' : 's'} with a book figure ${uncountedWithBook == 1 ? 'was' : 'were'} not counted; this check says nothing about ${uncountedWithBook == 1 ? 'it' : 'them'}.',
      if (noBookFigure.isNotEmpty)
        '${noBookFigure.length} item${noBookFigure.length == 1 ? '' : 's'} had no book figure and ${noBookFigure.length == 1 ? 'is' : 'are'} left out entirely.',
      'Nothing is extrapolated to the rest of the shop.',
    ];
    return parts.join(' ');
  }
}
