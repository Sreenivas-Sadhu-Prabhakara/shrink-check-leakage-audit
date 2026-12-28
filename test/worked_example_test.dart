import 'package:flutter_test/flutter_test.dart';
import 'package:shrink_check/domain/book.dart';
import 'package:shrink_check/domain/credit_check.dart';
import 'package:shrink_check/domain/model.dart';
import 'package:shrink_check/domain/spot_count.dart';

/// The made-up example on docs/index.html, figure for figure, so the page
/// and the code cannot drift apart.
void main() {
  test('docs worked example', () {
    final t = DateTime(2026, 12, 28, 9);
    var d = AppData.empty.setCurrency(Currency.inr).data;
    d = d.addItem('tea', 'Tea 1kg pack', Unit.pcs, 40000).data;
    d = d.addItem('ghee', 'Ghee 1L', Unit.pcs, 55000).data;
    d = d.addItem('cig', 'Cigarettes (pack)', Unit.pcs, 9500).data;
    d = d.addItem('dal', 'Toor dal', Unit.kg, 12050).data;
    d = d.startCheck('c', t).data;
    d = d.setBook('tea', 20000).data.setBook('ghee', 10000).data.setBook('cig', 40000).data.setBook('dal', 12500).data;
    d = d.pickTop(3).data.startCount(t).data;
    d = d.setSoldSince('tea', 1000).data.setCounted('tea', 17000).data;
    d = d.setCounted('ghee', 11000).data.setCounted('cig', 38000).data;
    var n = 0;
    CreditEntry e(Side s, Kind k, String day, String who, int amt) =>
        CreditEntry(id: 'e${n++}', side: s, kind: k, day: parseDay(day)!, customer: who, amountMinor: amt);
    for (final x in [
      e(Side.creditBook, Kind.repayment, '2026-12-20', 'Ramesh', 50000),
      e(Side.creditBook, Kind.repayment, '2026-12-21', 'Lata', 30000),
      e(Side.creditBook, Kind.creditSale, '2026-12-21', 'Suresh K', 25000),
      e(Side.cashBook, Kind.repayment, '2026-12-20', 'ramesh', 50000),
      e(Side.cashBook, Kind.creditSale, '2026-12-21', 'Suresh', 25000),
    ]) {
      d = d.addEntry(x).data;
    }
    final c = d.draft!;
    final s = c.spot;
    expect(s.totalBookMinor, 1880625);
    expect(s.countedBookMinor, 1730000);
    expect(s.coverageBp, 9199);
    expect([for (final r in s.withStatus(LineStatus.shortage)) r.valueMinor], [-80000, -19000]);
    expect(s.surplusMinor, 55000);
    expect(s.headline(Currency.inr), 'Short by ₹990.00 at cost, on 2 of the 3 items counted.');
    expect(s.coverageNote(Currency.inr), contains('91.99%'));
    expect(s.coverageNote(Currency.inr), contains('1 item with a book figure was not counted'));

    final cr = c.credit;
    expect(cr.matched.single.$1.customer, 'Ramesh');
    expect(cr.unmatched.map((u) => u.entry.customer), unorderedEquals(['Lata', 'Suresh K', 'Suresh']));
    expect(cr.total(Side.creditBook, Kind.repayment), 30000);
    final sk = cr.unmatched.firstWhere((u) => u.entry.customer == 'Suresh K');
    expect(sk.lookAlikes.single.entry.customer, 'Suresh');
    expect(sk.meaning, contains('left unbilled'));
  });
}
