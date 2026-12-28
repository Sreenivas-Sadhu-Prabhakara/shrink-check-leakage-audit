import 'package:flutter_test/flutter_test.dart';
import 'package:shrink_check/domain/model.dart';
import 'package:shrink_check/domain/numbers.dart';

void main() {
  group('typed numbers (trap 25: commas)', () {
    int? qty(String s) => Unit.kg.parse(s).value;
    int? money(String s) => Currency.inr.parse(s).value;

    test('Indian and international thousands grouping are both read', () {
      expect(money('1,00,000'), 10000000);
      expect(money('100,000'), 10000000);
      expect(money('12,34,567.50'), 123456750);
      expect(money('1,234,567'), 123456700);
      expect(money('₹1,250'), 125000);
      expect(money('₱ 80.50'), 8050);
    });

    test('a decimal comma or a misplaced group is refused, naming what was typed', () {
      for (final s in ['1,5', '80,50', '1,00,00', '12,5,000', '1,0000', ',500']) {
        final p = parseFixed(s, 2, max: maxCostMinor);
        expect(p.isOk, isFalse, reason: s);
        expect(p.error, contains(s), reason: s);
      }
      expect(Unit.kg.parse('1,5').error, contains('use a point'));
    });

    test('blank is not zero', () {
      expect(Unit.kg.parse('').isBlank, isTrue);
      expect(Unit.kg.parse('  ').isBlank, isTrue);
      expect(Unit.kg.parse('0').value, 0);
    });

    test('quantities take up to three decimals, pieces none', () {
      expect(qty('2.5'), 2500);
      expect(qty('0.125'), 125);
      expect(Unit.kg.parse('0.1255').isOk, isFalse);
      expect(Unit.pcs.parse('12').value, 12000);
      expect(Unit.pcs.parse('1.5').error, contains('whole numbers'));
      expect(Unit.pcs.parse('2.000').value, 2000); // 2 is 2, however it is written
    });

    test('negatives, double points, stray text and huge numbers are refused', () {
      for (final s in ['-3', '1.2.3', '12a', '.5', '5.', '99999999999999']) {
        expect(Unit.kg.parse(s).isOk, isFalse, reason: s);
        expect(Unit.kg.parse(s).isBlank, isFalse, reason: s);
      }
    });
  });

  group('exact arithmetic', () {
    test('mulDivRound rounds half away from zero', () {
      expect(mulDivRound(1500, 1, 1000), 2); // 1.5 → 2
      expect(mulDivRound(-1500, 1, 1000), -2); // −1.5 → −2
      expect(mulDivRound(1499, 1, 1000), 1);
      expect(mulDivRound(-1499, 1, 1000), -1);
      expect(mulDivRound(250, 4001, 1000), 1000); // 0.25 kg × ₹40.01 = 1000.25 paise
    });

    test('large quantity × large price stays exact (no 2^53 drift on the web)', () {
      expect(mulDivRound(maxQtyMilli, maxCostMinor, 1000), 999999998000000);
    });

    test('formatting groups the Indian and international way', () {
      expect(Currency.inr.format(123456750), '₹12,34,567.50');
      expect(Currency.php.format(123456750), '₱1,234,567.50');
      expect(Currency.inr.format(-4000), '−₹40.00');
      expect(Unit.kg.format(2500, Grouping.indian), '2.5 kg');
      expect(Unit.pcs.format(-3000, Grouping.indian, signed: true), '−3 pcs');
    });
  });

  group('names typed two ways (trap 20)', () {
    test('case, spaces and punctuation are ignored', () {
      expect(normaliseName('Amul Butter 500g'), normaliseName('amul-butter 500 G'));
    });
    test('look-alikes are caught but different things are not', () {
      expect(looksAlike(normaliseName('Ramesh'), normaliseName('Ramesh bhai')), isTrue);
      expect(looksAlike(normaliseName('Suresh'), normaliseName('Suresg')), isTrue);
      expect(looksAlike(normaliseName('Rice'), normaliseName('Oil')), isFalse);
    });
  });
}
