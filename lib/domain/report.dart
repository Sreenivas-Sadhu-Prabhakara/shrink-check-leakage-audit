/// A finished (or draft) check as plain text and CSV, for copying out of the
/// phone. The layout is this tool's own; it is not any prescribed form.
library;

import 'book.dart';
import 'credit_check.dart';
import 'numbers.dart';
import 'spot_count.dart';

String _time(DateTime? t) =>
    t == null ? '—' : '${formatDay(t)} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

String _qty(int? m, CountLine l, Grouping g) => m == null ? '—' : l.unit.format(m, g);

/// What one line came to, in words.
String describe(LineResult r, Check c) {
  final g = c.currency.grouping;
  final l = r.line;
  switch (r.status) {
    case LineStatus.notCounted:
      return 'Selected but not counted.';
    case LineStatus.cannotJudge:
      return r.reason!;
    case LineStatus.match:
      return 'Count matches the book.';
    case LineStatus.shortage:
    case LineStatus.surplus:
      final word = r.status == LineStatus.shortage ? 'Short' : 'Over';
      final s =
          '$word ${l.unit.format(r.varianceMilli!.abs(), g)} = ${c.currency.format(r.valueMinor!.abs())} at cost.';
      return r.roundsToZero
          ? '$s The difference is worth less than one ${c.currency.minorOne} at cost, so its value rounds to zero; the difference in quantity is still real.'
          : s;
  }
}

String textReport(Check c) {
  final cur = c.currency;
  final g = cur.grouping;
  final spot = c.spot;
  final credit = c.credit;
  final b = StringBuffer()
    ..writeln('SHRINK CHECK — spot count, not a full stock-take')
    ..writeln(c.finishedAt == null ? 'DRAFT — not finished' : 'Finished ${_time(c.finishedAt)}')
    ..writeln('Count started ${_time(c.countStartedAt)} · currency ${cur.code} · values at cost price')
    ..writeln()
    ..writeln(spot.headline(cur))
    ..writeln(spot.coverageNote(cur));
  if (spot.surplusMinor > 0) {
    b.writeln(
      'Surplus found: ${cur.format(spot.surplusMinor)} at cost. Kept apart; it is not set off against the shortage.',
    );
  }
  b.writeln();
  for (final r in spot.results) {
    final l = r.line;
    b
      ..writeln('* ${l.name} (${cur.format(l.costMinor)}/${l.unit.code})')
      ..writeln(
        '  book ${_qty(l.bookMilli, l, g)} − sold since ${_qty(l.soldSinceMilli ?? 0, l, g)}'
        ' = expected ${_qty(r.expectedMilli, l, g)}; counted ${_qty(l.countedMilli, l, g)}',
      )
      ..writeln('  ${describe(r, c)}');
    if (l.bookChangedAfterCount) b.writeln('  ! The book figure was changed after the count started.');
  }
  b
    ..writeln()
    ..writeln(
      'CREDIT ENTRIES AGAINST CASH (dates up to ${c.windowDays} day${c.windowDays == 1 ? '' : 's'} apart may pair)',
    )
    ..writeln(credit.headline());
  for (final u in credit.unmatched) {
    final e = u.entry;
    b
      ..writeln(
        '* ${formatDay(e.day)} ${e.customer} ${cur.format(e.amountMinor)} — ${e.kind.label}, in ${e.side.label} only',
      )
      ..writeln('  ${u.meaning}');
    for (final la in u.lookAlikes) {
      b.writeln(
        '  ? possible partner: ${formatDay(la.entry.day)} ${la.entry.customer} ${cur.format(la.entry.amountMinor)} (${la.why})',
      );
    }
  }
  b
    ..writeln()
    ..writeln(
      'This check is only as good as the book figures and counts typed in. It does not say who took anything, '
      'and it does not cover items that were not counted.',
    );
  return b.toString();
}

String _csv(String s) => RegExp(r'[",\n]').hasMatch(s) ? '"${s.replaceAll('"', '""')}"' : s;

/// One row per selected item. Quantities in the item's unit, money in major
/// units with two decimals, no grouping commas.
String csvReport(Check c) {
  final rows = <List<String>>[
    [
      'item',
      'unit',
      'cost_per_unit',
      'book',
      'sold_since',
      'expected',
      'counted',
      'difference',
      'difference_value',
      'status',
      'book_changed_after_count',
      'currency',
    ],
  ];
  String q(int? m) =>
      m == null ? '' : formatFixed(m, 3, Grouping.western, trim: true).replaceAll(',', '').replaceAll('−', '-');
  String money(int? m) => m == null ? '' : formatFixed(m, 2, Grouping.western).replaceAll(',', '').replaceAll('−', '-');
  for (final r in c.spot.results) {
    final l = r.line;
    rows.add([
      l.name,
      l.unit.code,
      money(l.costMinor),
      q(l.bookMilli),
      q(l.soldSinceMilli ?? 0),
      q(r.expectedMilli),
      q(l.countedMilli),
      q(r.varianceMilli),
      money(r.valueMinor),
      r.status.name,
      l.bookChangedAfterCount ? 'yes' : 'no',
      c.currency.code,
    ]);
  }
  return rows.map((r) => r.map(_csv).join(',')).join('\n');
}
