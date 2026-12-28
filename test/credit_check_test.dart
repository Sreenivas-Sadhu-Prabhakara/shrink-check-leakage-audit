import 'package:flutter_test/flutter_test.dart';
import 'package:shrink_check/domain/credit_check.dart';

var _n = 0;
CreditEntry e(Side side, Kind kind, String day, String who, int amount) => CreditEntry(
  id: 'e${_n++}'.padLeft(4, '0'),
  side: side,
  kind: kind,
  day: parseDay(day)!,
  customer: who,
  amountMinor: amount,
);

const cb = Side.creditBook, cash = Side.cashBook, sale = Kind.creditSale, rep = Kind.repayment;

void main() {
  test('dates are read strictly', () {
    expect(parseDay('2026-12-28'), DateTime.utc(2026, 12, 28));
    expect(parseDay('2026-02-30'), isNull);
    expect(parseDay('28-12-2026'), isNull);
    expect(parseDay('2026-1-5'), isNull);
  });

  test('a repayment in the credit book with no money in the cash book is flagged', () {
    final r = reconcile([
      e(cb, rep, '2026-12-20', 'Ramesh', 50000),
      e(cash, rep, '2026-12-20', 'Ramesh', 50000),
      e(cb, rep, '2026-12-21', 'Lata', 30000), // no cash for it
    ]);
    expect(r.matched, hasLength(1));
    final u = r.unmatched.single;
    expect(u.entry.customer, 'Lata');
    expect(u.meaning, contains('no money for it in the cash book'));
    expect(r.total(cb, rep), 30000);
  });

  test('one cash receipt cannot cover two repayments', () {
    final r = reconcile([
      e(cb, rep, '2026-12-20', 'Ramesh', 50000),
      e(cb, rep, '2026-12-20', 'Ramesh', 50000),
      e(cash, rep, '2026-12-20', 'Ramesh', 50000),
    ]);
    expect(r.matched, hasLength(1));
    expect(r.unmatched, hasLength(1));
  });

  test('offsetting errors do not cancel out: totals agree but lines do not', () {
    // Both sides total ₹800, but the customers differ.
    final r = reconcile([
      e(cb, rep, '2026-12-20', 'Ramesh', 50000),
      e(cb, rep, '2026-12-20', 'Lata', 30000),
      e(cash, rep, '2026-12-20', 'Ramesh', 30000),
      e(cash, rep, '2026-12-20', 'Lata', 50000),
    ]);
    expect(r.matched, isEmpty);
    expect(r.unmatched, hasLength(4));
    // and each points at the near-partner with the same name
    expect(r.unmatched.first.lookAlikes.first.why, 'same customer, different amount');
  });

  test('names typed two ways pair once case, spaces and punctuation are ignored', () {
    final r = reconcile([
      e(cb, sale, '2026-12-20', 'Asha Rao', 12000),
      e(cash, sale, '2026-12-20', 'asha rao.', 12000),
    ]);
    expect(r.matched, hasLength(1));
    expect(r.unmatched, isEmpty);
  });

  test('a spelling difference is shown as a look-alike, never paired silently', () {
    final r = reconcile([
      e(cb, sale, '2026-12-20', 'Ramesh', 12000),
      e(cash, sale, '2026-12-20', 'Ramesh bhai', 12000),
    ]);
    expect(r.matched, isEmpty);
    expect(r.unmatched, hasLength(2));
    expect(r.unmatched.first.lookAlikes.single.why, contains('name spelt differently'));
  });

  test('a bill on credit missing from the credit book says nobody will collect it', () {
    final r = reconcile([e(cash, sale, '2026-12-20', 'Ramesh', 12000)]);
    expect(r.unmatched.single.meaning, contains('Nobody will ever collect it'));
    expect(r.headline(), contains('Only one side was entered'));
  });

  test('credit with no bill says the goods may have left unbilled', () {
    final r = reconcile([e(cb, sale, '2026-12-20', 'Ramesh', 12000), e(cash, sale, '2026-12-20', 'Lata', 5000)]);
    expect(r.unmatched.firstWhere((u) => u.entry.side == cb).meaning, contains('left unbilled'));
  });

  test('the date window pairs a next-day entry only when allowed', () {
    final entries = [e(cb, rep, '2026-12-20', 'Ramesh', 50000), e(cash, rep, '2026-12-21', 'Ramesh', 50000)];
    final strict = reconcile(entries);
    expect(strict.matched, isEmpty);
    expect(strict.unmatched.first.lookAlikes.single.why, 'same customer and amount, but 1 day apart');
    expect(reconcile(entries, windowDays: 1).matched, hasLength(1));
  });

  test('pairing in date order pairs as many as possible', () {
    // Greedy by first-found would pair 20↔21 and leave 21 and 22 stranded.
    final r = reconcile([
      e(cb, rep, '2026-12-20', 'R', 100),
      e(cb, rep, '2026-12-22', 'R', 100),
      e(cash, rep, '2026-12-21', 'R', 100),
      e(cash, rep, '2026-12-23', 'R', 100),
    ], windowDays: 1);
    expect(r.matched, hasLength(2));
  });

  test('no entries is "not done", not "all reconciled"', () {
    final r = reconcile([]);
    expect(r.notDone, isTrue);
    expect(r.headline(), startsWith('Credit check not done'));
  });

  test('all paired still says only the lines entered were checked', () {
    final r = reconcile([e(cb, rep, '2026-12-20', 'R', 100), e(cash, rep, '2026-12-20', 'R', 100)]);
    expect(r.headline(), contains('Only the lines entered were checked'));
  });
}
