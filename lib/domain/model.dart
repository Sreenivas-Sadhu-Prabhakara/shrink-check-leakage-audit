/// The things the shop owner types in: currency, stock items, and the units
/// they are counted in.
library;

import 'numbers.dart';

/// Largest stock quantity a field accepts: 9,99,999.999 units, in thousandths.
const int maxQtyMilli = 999999999;

/// Largest unit cost a field accepts: 99,99,999.99, in minor units.
const int maxCostMinor = 999999999;

/// The two currencies, both 100 minor units to one major unit.
enum Currency {
  inr('INR', '₹', Grouping.indian, 'paisa'),
  php('PHP', '₱', Grouping.western, 'centavo');

  const Currency(this.code, this.symbol, this.grouping, this.minorOne);
  final String code;
  final String symbol;
  final Grouping grouping;
  final String minorOne;

  static Currency? fromCode(Object? code) {
    for (final c in values) {
      if (c.code == code) return c;
    }
    return null;
  }

  /// `₹1,23,456.50`, or `−₹40.00` for a negative amount.
  String format(int minor, {bool signed = false}) {
    final body = formatFixed(minor.abs(), 2, grouping);
    if (minor < 0) return '−$symbol$body';
    return signed && minor > 0 ? '+$symbol$body' : '$symbol$body';
  }

  Parsed parse(String s) => parseFixed(s, 2, max: maxCostMinor);
}

/// How an item is counted. Pieces are whole numbers; the rest take up to
/// three decimals (grams, millilitres, millimetres).
enum Unit {
  pcs('pcs', 'pieces / packs', 0),
  kg('kg', 'kilograms', 3),
  litre('L', 'litres', 3),
  metre('m', 'metres', 3);

  const Unit(this.code, this.label, this.decimals);
  final String code;
  final String label;
  final int decimals;

  static Unit? fromCode(Object? code) {
    for (final u in values) {
      if (u.code == code) return u;
    }
    return null;
  }

  /// Reads a typed quantity into thousandths of a unit.
  Parsed parse(String s) {
    final p = parseFixed(s, 3, max: maxQtyMilli);
    if (p.isOk && decimals == 0 && p.value! % 1000 != 0) {
      return Parsed.bad('"${s.trim()}" — $label are counted in whole numbers.');
    }
    return p;
  }

  /// `1,250 pcs`, `2.5 kg`, `−0.25 kg`.
  String format(int milli, Grouping g, {bool signed = false}) =>
      '${formatFixed(milli, 3, g, trim: true, signed: signed)} $code';
}

/// Lower case, with spaces and punctuation removed, so "Amul Butter 500g",
/// "amul butter 500 g" and "AMUL-BUTTER 500G" are one thing.
String normaliseName(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9\u0080-\uffff]'), '');

/// Edit distance, for showing look-alike names beside a result.
int editDistance(String a, String b) {
  if (a == b) return 0;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      final del = prev[j] + 1, ins = cur[j - 1] + 1, sub = prev[j - 1] + cost;
      cur[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Two normalised names that are probably the same thing typed two ways.
bool looksAlike(String a, String b) {
  if (a.isEmpty || b.isEmpty || a == b) return false;
  if (a.startsWith(b) || b.startsWith(a)) return true;
  final limit = (a.length < b.length ? a.length : b.length) <= 4 ? 1 : 2;
  return editDistance(a, b) <= limit;
}

/// One stock item in the shop's list, with its cost price per unit.
class Item {
  const Item({required this.id, required this.name, required this.unit, required this.costMinor});

  final String id;
  final String name;
  final Unit unit;

  /// Cost price of one unit (one piece, one kg …) in minor units.
  final int costMinor;

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'unit': unit.code, 'costMinor': costMinor};

  static Item fromJson(Object? j) {
    final m = asMap(j, 'item');
    return Item(
      id: asString(m['id'], 'item id'),
      name: asString(m['name'], 'item name'),
      unit: Unit.fromCode(m['unit']) ?? (throw FormatException('unknown unit ${m['unit']}')),
      costMinor: asInt(m['costMinor'], 'item cost', min: 1, max: maxCostMinor),
    );
  }
}

// Strict readers for stored JSON: a damaged file must fail loudly, never load
// as a quietly different set of numbers.

Map<String, Object?> asMap(Object? j, String what) =>
    j is Map<String, Object?> ? j : throw FormatException('$what is not an object');

List<Object?> asList(Object? j, String what) => j is List<Object?> ? j : throw FormatException('$what is not a list');

String asString(Object? j, String what) => j is String ? j : throw FormatException('$what is not text');

int asInt(Object? j, String what, {int min = -maxQtyMilli * 1000, int max = maxQtyMilli * 1000}) {
  if (j is! int || j < min || j > max) throw FormatException('$what is not a valid whole number: $j');
  return j;
}

int? asIntOrNull(Object? j, String what, {int min = 0, int max = maxQtyMilli}) =>
    j == null ? null : asInt(j, what, min: min, max: max);

bool asBool(Object? j, String what) => j is bool ? j : throw FormatException('$what is not true/false');

DateTime asTime(Object? j, String what) =>
    DateTime.tryParse(asString(j, what)) ?? (throw FormatException('$what is not a time'));

DateTime? asTimeOrNull(Object? j, String what) => j == null ? null : asTime(j, what);
