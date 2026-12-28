/// Exact fixed-point numbers for money and stock.
///
/// Every amount is an `int` of minor units: paise or centavos for money
/// (scale 2) and thousandths of a unit for stock (scale 3: grams in a kilo,
/// millilitres in a litre). Nothing in this app is ever a `double`.
///
/// Pure Dart: nothing in `lib/domain/` imports Flutter.
library;

/// The result of reading one typed number.
///
/// A blank field is [isBlank] — "not entered" — which is never the same as
/// zero. A field that cannot be read has an [error] that says what was typed.
class Parsed {
  const Parsed._(this.value, this.error);

  const Parsed.blank() : this._(null, null);
  const Parsed.ok(int v) : this._(v, null);
  const Parsed.bad(String e) : this._(null, e);

  /// The number in minor units, or null when blank or unreadable.
  final int? value;

  /// Why the text could not be read, or null.
  final String? error;

  bool get isBlank => value == null && error == null;
  bool get isOk => value != null;
}

final RegExp _indianGroups = RegExp(r'^\d{1,2}(,\d{2})*,\d{3}$');
final RegExp _westernGroups = RegExp(r'^\d{1,3}(,\d{3})+$');
final RegExp _digits = RegExp(r'^\d+$');

/// Reads [input] as a non-negative number with at most [scale] decimals and
/// returns it multiplied by 10^[scale].
///
/// A comma is accepted only as a well-formed thousands separator, in Indian
/// (`1,00,000`) or international (`100,000`) grouping. Anything else — `1,5`,
/// `1,00,00`, `80,50` — is refused, because stripping the comma would turn a
/// decimal comma into a number ten or a hundred times too big.
Parsed parseFixed(String input, int scale, {required int max}) {
  var s = input.trim();
  for (final symbol in const ['₹', '₱', 'Rs.', 'Rs', 'PHP', 'INR']) {
    if (s.startsWith(symbol)) {
      s = s.substring(symbol.length).trim();
      break;
    }
  }
  if (s.isEmpty) return const Parsed.blank();
  if (s.startsWith('-')) return Parsed.bad('"$input" is negative. Enter 0 or more.');

  final parts = s.split('.');
  if (parts.length > 2) return Parsed.bad('"$input" has more than one point.');
  final whole = parts[0];
  final frac = parts.length == 2 ? parts[1] : '';
  if (whole.isEmpty) return Parsed.bad('Write "$input" with a 0 in front, like 0$s.');
  if (parts.length == 2 && frac.isEmpty) return Parsed.bad('"$input" ends in a point.');

  String wholeDigits;
  if (whole.contains(',')) {
    if (!_indianGroups.hasMatch(whole) && !_westernGroups.hasMatch(whole)) {
      return Parsed.bad(
        'Cannot read the comma in "$input". Commas only separate thousands '
        '(1,00,000 or 100,000). For a part, use a point: 1.5',
      );
    }
    wholeDigits = whole.replaceAll(',', '');
  } else {
    wholeDigits = whole;
  }
  if (!_digits.hasMatch(wholeDigits) || (frac.isNotEmpty && !_digits.hasMatch(frac))) {
    return Parsed.bad('"$input" is not a number.');
  }
  if (frac.length > scale) {
    return Parsed.bad(
      scale == 0 ? '"$input" must be a whole number.' : '"$input" has more than $scale decimal places.',
    );
  }
  if (wholeDigits.length > 12) return Parsed.bad('"$input" is too large.');
  final fracDigits = frac.padRight(scale, '0');
  final v = int.parse(wholeDigits) * _pow10(scale) + (fracDigits.isEmpty ? 0 : int.parse(fracDigits));
  if (v > max) return Parsed.bad('"$input" is too large for this field.');
  return Parsed.ok(v);
}

int _pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

/// `a * b / d`, rounded half away from zero, exactly.
///
/// BigInt because on the web an `int` is a double above 2^53, and a stock
/// value is a quantity in thousandths times a price in paise.
int mulDivRound(int a, int b, int d) {
  final p = BigInt.from(a) * BigInt.from(b);
  final q = BigInt.from(d);
  final neg = p.isNegative;
  final abs = p.abs();
  var r = abs ~/ q;
  if ((abs % q) * BigInt.two >= q) r += BigInt.one;
  return (neg ? -r : r).toInt();
}

/// [part] as a share of [whole] in basis points (10000 = 100%), rounded
/// down, so a share short of the whole never reads as 100%.
int shareBp(int part, int whole) => (BigInt.from(part) * BigInt.from(10000) ~/ BigInt.from(whole)).toInt();

/// How the digits left of the point are grouped.
enum Grouping { indian, western }

/// Groups a string of digits: `1234567` → `12,34,567` or `1,234,567`.
String groupDigits(String digits, Grouping g) {
  if (digits.length <= 3) return digits;
  final last3 = digits.substring(digits.length - 3);
  final rest = digits.substring(0, digits.length - 3);
  final size = g == Grouping.indian ? 2 : 3;
  final out = <String>[];
  var end = rest.length;
  while (end > 0) {
    final start = end - size < 0 ? 0 : end - size;
    out.insert(0, rest.substring(start, end));
    end = start;
  }
  return '${out.join(',')},$last3';
}

/// Formats [v] minor units at [scale]. With [trim], trailing zero decimals are
/// dropped (`1.500` → `1.5`, `2.000` → `2`).
String formatFixed(int v, int scale, Grouping g, {bool trim = false, bool signed = false}) {
  final neg = v < 0;
  final abs = v.abs();
  final unit = _pow10(scale);
  final whole = groupDigits((abs ~/ unit).toString(), g);
  var frac = scale == 0 ? '' : (abs % unit).toString().padLeft(scale, '0');
  if (trim) frac = frac.replaceFirst(RegExp(r'0+$'), '');
  final sign = neg ? '−' : (signed && v > 0 ? '+' : '');
  return frac.isEmpty ? '$sign$whole' : '$sign$whole.$frac';
}
