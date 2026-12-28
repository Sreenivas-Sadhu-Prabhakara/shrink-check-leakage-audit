import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shrink_check/domain/book.dart';
import 'package:shrink_check/domain/credit_check.dart';
import 'package:shrink_check/domain/model.dart';
import 'package:shrink_check/domain/report.dart';
import 'package:shrink_check/domain/spot_count.dart';

final t0 = DateTime(2026, 12, 28, 9, 0);

AppData shop() {
  var d = AppData.empty.setCurrency(Currency.inr).data;
  d = d.addItem('tea', 'Tea 1kg', Unit.pcs, 40000).data;
  d = d.addItem('ghee', 'Ghee 1L', Unit.pcs, 55000).data;
  d = d.addItem('dal', 'Toor dal', Unit.kg, 12000).data;
  return d.startCheck('c1', t0).data;
}

void main() {
  test('the same item typed two ways is refused, naming the existing one', () {
    final o = shop().addItem('x', 'tea 1 KG', Unit.pcs, 100);
    expect(o.message, contains('"Tea 1kg" is already in the list'));
    expect(o.data.items, hasLength(3));
    expect(shop().lookAlikes('Tea 1 kgs').single.name, 'Tea 1kg');
  });

  test('an item needs a cost: a zero cost would value every loss at nothing', () {
    expect(shop().addItem('x', 'Salt', Unit.kg, 0).message, contains('cannot be zero'));
  });

  test('the currency is fixed once items exist', () {
    final o = shop().setCurrency(Currency.php);
    expect(o.message, contains('cannot change'));
    expect(o.data.currency, Currency.inr);
  });

  test('a finished check keeps the cost it was valued at (trap 15)', () {
    var d = shop();
    d = d.setBook('tea', 20000).data.setSelected('tea', true).data.startCount(t0).data;
    d = d.setCounted('tea', 18000).data.finish(t0.add(const Duration(minutes: 9))).data;
    expect(d.finished.single.spot.shortageMinor, -80000);
    // The tea price changes next week.
    d = d.editItem('tea', 'Tea 1kg', Unit.pcs, 90000).data;
    expect(d.finished.single.spot.shortageMinor, -80000);
    expect(d.finished.single.lines.firstWhere((l) => l.itemId == 'tea').costMinor, 40000);
    expect(d.draft, isNull);
  });

  test('changing an item’s unit clears its figures in the check and says so (trap 21)', () {
    var d = shop().setBook('dal', 5000).data.setSelected('dal', true).data.setCounted('dal', 4800).data;
    final o = d.editItem('dal', 'Toor dal', Unit.pcs, 12000);
    expect(o.message, contains('were cleared'));
    final l = o.data.draft!.line('dal')!;
    expect(l.bookMilli, isNull);
    expect(l.countedMilli, isNull);
    expect(l.unit, Unit.pcs);
  });

  test('removing an item with figures in the check says what went with it (trap 24)', () {
    final d = shop().setBook('tea', 20000).data;
    final o = d.removeItem('tea');
    expect(o.message, contains('"Tea 1kg" was removed, with its book figure and count'));
    expect(o.data.draft!.line('tea'), isNull);
    expect(d.removeItem('ghee').message, isNull);
  });

  test('a cost change in the item list flows into the check in progress', () {
    final d = shop().editItem('ghee', 'Ghee 1 L', Unit.pcs, 60000).data;
    expect(d.draft!.line('ghee')!.costMinor, 60000);
    expect(d.draft!.line('ghee')!.name, 'Ghee 1 L');
  });

  test('a book figure changed after the count started is kept and marked', () {
    var d = shop().setBook('tea', 20000).data.setSelected('tea', true).data;
    expect(d.draft!.line('tea')!.bookChangedAfterCount, isFalse);
    d = d.startCount(t0).data.setCounted('tea', 17000).data;
    d = d.setBook('tea', 20000).data; // same figure re-entered: not a change
    expect(d.draft!.line('tea')!.bookChangedAfterCount, isFalse);
    d = d.setBook('tea', 17000).data; // book "fixed" to match the count
    expect(d.draft!.line('tea')!.bookChangedAfterCount, isTrue);
    d = d.setBook('tea', 20000).data; // and back: the mark stays
    expect(d.draft!.line('tea')!.bookChangedAfterCount, isTrue);
    expect(textReport(d.draft!), contains('changed after the count started'));
  });

  test('deselecting an item drops its count, so it cannot reappear later', () {
    var d = shop().setBook('tea', 20000).data.setSelected('tea', true).data.setCounted('tea', 1000).data;
    d = d.setSelected('tea', false).data.setSelected('tea', true).data;
    expect(d.draft!.line('tea')!.countedMilli, isNull);
  });

  test('pick top N selects exactly those and warns when fewer can be ranked', () {
    var d = shop().setBook('tea', 20000).data.setBook('ghee', 10000).data; // ₹8,000 and ₹5,500
    d = d.setSelected('dal', true).data;
    final o = d.pickTop(1);
    expect(
      [
        for (final l in o.data.draft!.lines)
          if (l.selected) l.itemId,
      ],
      ['tea'],
    );
    expect(d.pickTop(5).message, contains('Only 2 items have a book figure'));
  });

  // Review: re-picking after counting silently cleared the counts of items
  // that dropped out of the top N, so a counted shortage could vanish.
  test('re-picking refuses to throw away counts already typed, naming them', () {
    var d = shop().setBook('tea', 20000).data.setBook('ghee', 10000).data; // ₹8,000 and ₹5,500
    d = d.pickTop(2).data.startCount(t0).data.setCounted('ghee', 8000).data;
    d = d.setBook('ghee', 1000).data.setBook('dal', 50000).data; // ghee now ₹550, dal ₹6,000
    final o = d.pickTop(2);
    expect(identical(o.data, d), isTrue);
    expect(o.message, contains('"Ghee 1L"'));
    expect(o.data.draft!.line('ghee')!.countedMilli, 8000);
    // Lines with nothing typed yet are still re-picked freely.
    final fresh = shop().setBook('tea', 20000).data.setBook('ghee', 10000).data.pickTop(2).data;
    expect(fresh.setBook('dal', 50000).data.pickTop(2).message, isNull);
  });

  test('an empty check cannot be finished', () {
    expect(shop().finish(t0).message, contains('before finishing'));
  });

  test('a credit line needs a customer name', () {
    final o = shop().addEntry(
      CreditEntry(
        id: 'x',
        side: Side.cashBook,
        kind: Kind.creditSale,
        day: parseDay('2026-12-20')!,
        customer: ' ',
        amountMinor: 100,
      ),
    );
    expect(o.message, contains('customer'));
  });

  test('round trip through JSON gives the same document', () {
    var d = shop().setBook('dal', 12500).data.setSelected('dal', true).data.startCount(t0).data;
    d = d.setCounted('dal', 12250).data;
    d = d
        .addEntry(
          CreditEntry(
            id: 'e1',
            side: Side.creditBook,
            kind: Kind.repayment,
            day: parseDay('2026-12-20')!,
            customer: 'Lata',
            amountMinor: 30000,
          ),
        )
        .data;
    final again = AppData.fromJson(jsonDecode(jsonEncode(d.toJson())));
    expect(jsonEncode(again.toJson()), jsonEncode(d.toJson()));
    expect(again.draft!.spot.results.single.valueMinor, -3000);
  });

  group('a damaged document is refused, never opened as something else (trap 23)', () {
    final good = jsonEncode(shop().toJson());
    test('wrong or missing format tag', () {
      expect(() => AppData.fromJson({'items': []}), throwsFormatException);
    });
    test('a cost that became text or a fraction', () {
      final bad = good.replaceFirst('"costMinor":40000', '"costMinor":"40000"');
      expect(() => AppData.fromJson(jsonDecode(bad)), throwsFormatException);
      final frac = good.replaceFirst('"costMinor":40000', '"costMinor":400.5');
      expect(() => AppData.fromJson(jsonDecode(frac)), throwsFormatException);
    });
    test('an unknown unit', () {
      final bad = good.replaceFirst('"unit":"kg"', '"unit":"kgs"');
      expect(() => AppData.fromJson(jsonDecode(bad)), throwsFormatException);
    });
    test('cut-off JSON does not parse at all', () {
      expect(() => jsonDecode(good.substring(0, good.length ~/ 2)), throwsFormatException);
    });
  });

  test('report: draft stamped, spot count not a stock-take, coverage beside the headline', () {
    var d = shop().setBook('tea', 20000).data.setBook('ghee', 10000).data.setSelected('tea', true).data;
    d = d.startCount(t0).data.setCounted('tea', 20000).data;
    final txt = textReport(d.draft!);
    expect(txt, contains('DRAFT'));
    expect(txt, contains('not a full stock-take'));
    expect(txt, contains('No shortage in the 1 item counted.'));
    expect(txt, contains('59.25%')); // ₹8,000 of ₹13,500 = 59.259%, rounded down
    expect(txt, contains('Credit check not done'));
    final csv = csvReport(d.draft!).split('\n');
    expect(csv.first, startsWith('item,unit,cost_per_unit,book'));
    expect(csv[1], 'Tea 1kg,pcs,400.00,20,0,20,20,0,0.00,match,no,INR');
    // Review: the money columns now say which currency they are in.
    expect(csv.first, endsWith(',currency'));
  });

  test('report: a surplus is reported apart from the shortage', () {
    var d = shop().setBook('tea', 20000).data.setBook('ghee', 10000).data;
    d = d.setSelected('tea', true).data.setSelected('ghee', true).data.startCount(t0).data;
    d = d.setCounted('tea', 18000).data.setCounted('ghee', 11000).data;
    final c = d.draft!;
    expect(c.spot.withStatus(LineStatus.shortage).single.line.name, 'Tea 1kg');
    final txt = textReport(c);
    expect(txt, contains('Short by ₹800.00 at cost'));
    expect(txt, contains('Surplus found: ₹550.00 at cost. Kept apart'));
    expect(csvReport(c), contains('-800.00,shortage'));
  });
}
