import 'package:flutter_test/flutter_test.dart';
import 'package:shrink_check/domain/model.dart';
import 'package:shrink_check/domain/spot_count.dart';

CountLine line(
  String name,
  int costMinor, {
  Unit unit = Unit.pcs,
  int? book,
  int? sold,
  int? counted,
  bool selected = true,
}) => CountLine(
  itemId: name,
  name: name,
  unit: unit,
  costMinor: costMinor,
  bookMilli: book,
  soldSinceMilli: sold,
  countedMilli: counted,
  selected: selected,
);

void main() {
  const inr = Currency.inr;

  test('the pick is the items holding the most stock value, ties by name', () {
    final lines = [
      line('Ghee 1L', 55000, book: 10000), // ₹5,500
      line('Biscuits', 1000, book: 200000), // ₹2,000
      line('Tea 1kg', 40000, book: 20000), // ₹8,000
      line('Atta', 4000, unit: Unit.kg, book: 50000), // ₹2,000, ties Biscuits
      line('Soap', 3000), // no book figure: cannot be ranked
    ];
    expect(topByBookValue(lines, 3), ['Tea 1kg', 'Ghee 1L', 'Atta']);
    expect(topByBookValue(lines, 10), hasLength(4));
  });

  test('a shortage is valued at cost and a surplus is never netted against it', () {
    final r = SpotResult.of([
      line('Tea', 40000, book: 20000, counted: 17000), // short 3 × ₹400 = ₹1,200
      line('Ghee', 55000, book: 10000, counted: 11000), // over 1 × ₹550
    ]);
    expect(r.shortageMinor, -120000);
    expect(r.surplusMinor, 55000);
    expect(r.headline(inr), 'Short by ₹1,200.00 at cost, on 1 of the 2 items counted.');
  });

  test('an uncounted item is not a zero count', () {
    final r = SpotResult.of([
      line('Tea', 40000, book: 20000), // selected, left blank
      line('Ghee', 55000, book: 10000, counted: 10000),
    ]);
    expect(r.shortageMinor, 0, reason: 'a blank must not read as 20 missing');
    expect(r.withStatus(LineStatus.notCounted).single.line.name, 'Tea');
    expect(r.judgedCount, 1);
  });

  test('a clean result never reads as a clean shop: coverage is always stated', () {
    final r = SpotResult.of([
      line('Tea', 40000, book: 20000, counted: 20000), // ₹8,000 counted
      line('Rice', 5000, unit: Unit.kg, book: 400000, selected: false), // ₹20,000 not counted
      line('Matches', 200, selected: false), // no book figure
    ]);
    expect(r.headline(inr), 'No shortage in the 1 item counted.');
    expect(r.coverageBp, 2857); // 8000 / 28000 = 28.57%
    final note = r.coverageNote(inr);
    expect(note, contains('28.57%'));
    expect(note, contains('1 item with a book figure was not counted'));
    expect(note, contains('1 item had no book figure'));
    expect(note, contains('Nothing is extrapolated'));
    expect(r.headline(inr).toLowerCase(), isNot(contains('no leakage')));
  });

  // Review: coverage was rounded half up, so ₹2,49,992.01 of ₹2,50,002.01
  // counted read "100%" with an item left uncounted. A share is rounded down.
  test('coverage short of all the stock never reads as 100%', () {
    final r = SpotResult.of([
      line('Saffron tin', 24999201, book: 1000, counted: 1000),
      line('Matchbox', 100, book: 10000, selected: false),
    ]);
    expect(r.coverageBp, 9999);
    expect(r.coverageNote(inr), contains('99.99%'));
  });

  test('nothing counted says so instead of reporting no shortage', () {
    final r = SpotResult.of([line('Tea', 40000, book: 20000)]);
    expect(r.headline(inr), 'Nothing counted and compared yet.');
    expect(r.coverageBp, 0);
  });

  test('sales since the book figure are taken off before comparing', () {
    final r = SpotResult.of([line('Tea', 40000, book: 20000, sold: 2000, counted: 18000)]);
    expect(r.results.single.status, LineStatus.match);
    expect(r.results.single.expectedMilli, 18000);
  });

  test('selling more than the book figure is refused, not shown as surplus', () {
    final r = SpotResult.of([line('Tea', 40000, book: 2000, sold: 5000, counted: 1000)]);
    expect(r.results.single.status, LineStatus.cannotJudge);
    expect(r.results.single.reason, contains('wrong'));
    expect(r.surplusMinor, 0);
    expect(r.countedBookMinor, 0, reason: 'a line that cannot be judged is not coverage');
  });

  test('a count with no book figure cannot be judged', () {
    final r = SpotResult.of([line('Tea', 40000, counted: 3000)]);
    expect(r.results.single.status, LineStatus.cannotJudge);
    expect(r.judgedCount, 0);
  });

  test('loose goods: 0.25 kg short of ₹48.40/kg dal is ₹12.10', () {
    final r = SpotResult.of([line('Dal', 4840, unit: Unit.kg, book: 12500, counted: 12250)]);
    expect(r.results.single.varianceMilli, -250);
    expect(r.results.single.valueMinor, -1210);
  });

  test('a shortage worth under one paisa is still a shortage (trap 22)', () {
    final r = SpotResult.of([line('Salt', 20, unit: Unit.kg, book: 1000, counted: 999)]); // 1 g of ₹0.20/kg
    final x = r.results.single;
    expect(x.status, LineStatus.shortage);
    expect(x.valueMinor, 0);
    expect(x.roundsToZero, isTrue);
    expect(r.headline(inr), startsWith('Short by ₹0.00'));
  });

  test('each line is rounded once and the total is the sum of the lines', () {
    // Three lines each 0.0005 paise-ish: 1 g of ₹0.50/kg = 0.05 paise → 0 each
    // and 1 g of ₹5.00/kg = 0.5 paise → rounds to 1 each.
    final r = SpotResult.of([
      line('A', 500, unit: Unit.kg, book: 1000, counted: 999),
      line('B', 500, unit: Unit.kg, book: 1000, counted: 999),
      line('C', 500, unit: Unit.kg, book: 1000, counted: 999),
    ]);
    expect(r.results.map((x) => x.valueMinor), everyElement(-1));
    expect(r.shortageMinor, -3);
  });
}
