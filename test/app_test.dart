import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shrink_check/data/repository.dart';
import 'package:shrink_check/data/store.dart';
import 'package:shrink_check/domain/model.dart';
import 'package:shrink_check/main.dart';

Future<Store> pump(WidgetTester tester, {double textScale = 1.0, Store? store, bool dark = false}) async {
  if (dark) tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final s = store ?? Store(Repository.unavailable());
  await tester.pumpWidget(ShrinkCheckApp(store: s));
  await tester.pumpAndSettle();
  return s;
}

/// Scrolls the page's list from the top until [f] is built.
Future<void> reveal(WidgetTester tester, Finder f) async {
  if (f.evaluate().isNotEmpty) return;
  final list = find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first;
  tester.state<ScrollableState>(list).position.jumpTo(0);
  await tester.pumpAndSettle();
  if (f.evaluate().isNotEmpty) return;
  await tester.scrollUntilVisible(f, 200, scrollable: list, maxScrolls: 100);
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await reveal(tester, f);
  await tester.ensureVisible(f.first);
  await tester.pumpAndSettle();
  await tester.tap(f.first);
  await tester.pumpAndSettle();
}

/// Types into the field labelled [label]; with [item], the one on that
/// item's card.
Future<void> typeInto(WidgetTester tester, String label, String text, {String? item}) async {
  final card = item == null ? null : find.ancestor(of: find.text(item), matching: find.byType(Card));
  if (card != null) await reveal(tester, find.text(item!));
  final all = card == null
      ? find.widgetWithText(TextField, label)
      : find.descendant(of: card, matching: find.widgetWithText(TextField, label));
  await reveal(tester, all);
  final f = all.first;
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
}

/// The whole job, through the screens: list three items, read the book,
/// pick the top two, count them blind, enter credit lines, read the result,
/// finish, find it in History.
Future<void> wholeJob(WidgetTester tester) async {
  // Items
  await tap(tester, find.text('Items'));
  await tap(tester, find.text('₹ INR'));
  for (final (name, unit, cost) in [
    ('Tea 1kg', 'pieces / packs', '400'),
    ('Ghee 1L', 'pieces / packs', '550'),
    ('Toor dal', 'kilograms', '120'),
  ]) {
    await tap(tester, find.text('Add an item'));
    await typeInto(tester, 'Name', name);
    await tap(tester, find.text(unit));
    await typeInto(tester, 'Cost price per ${unit == 'kilograms' ? 'kg' : 'pcs'} (₹)', cost);
    await tap(tester, find.text('Add to the list'));
  }
  expect(find.text('Tea 1kg'), findsOneWidget);
  await tap(tester, find.text('Tea 1kg'));
  expect(find.text('Edit item'), findsOneWidget);
  await tap(tester, find.text('kilograms'));
  expect(find.textContaining('Changing the unit clears'), findsOneWidget);
  await tap(tester, find.text('Cancel'));

  // The same item typed again is refused.
  await tap(tester, find.text('Add an item'));
  await typeInto(tester, 'Name', 'tea 1 KG');
  expect(find.textContaining('Looks like "Tea 1kg"'), findsOneWidget);
  await typeInto(tester, 'Cost price per pcs (₹)', '1');
  await tap(tester, find.text('Add to the list'));
  expect(find.textContaining('is already in the list'), findsOneWidget);
  await tap(tester, find.text('Cancel'));
  tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
  await tester.pumpAndSettle();

  // Start the check, book figures
  await tap(tester, find.text('Check'));
  await tap(tester, find.text('Start a check'));
  await tap(tester, find.text('Book figures and what to count'));
  await typeInto(tester, 'On hand per the books', '20', item: 'Tea 1kg'); // tea ₹8,000
  await typeInto(tester, 'On hand per the books', '10', item: 'Ghee 1L'); // ghee ₹5,500
  await typeInto(tester, 'On hand per the books', '1,5', item: 'Toor dal'); // a decimal comma
  expect(find.textContaining('Cannot read the comma in "1,5"'), findsOneWidget);
  await typeInto(tester, 'On hand per the books', '12.5', item: 'Toor dal'); // dal ₹1,500
  await typeInto(tester, 'How many', '2');
  await tap(tester, find.text('Pick the top items by value'));
  expect(find.textContaining('2 chosen, holding ₹13,500.00 of ₹15,000.00 book value (90%)'), findsOneWidget);
  await back(tester);

  // Count, blind: the book figures are not on this page
  await tap(tester, find.text('Count, blind'));
  expect(find.text('On hand per the books'), findsNothing);
  await tap(tester, find.text('Start counting 2 items'));
  await typeInto(tester, 'Counted', '17', item: 'Tea 1kg');
  await typeInto(tester, 'Counted', '11', item: 'Ghee 1L');
  await back(tester);

  // Credit lines
  await tap(tester, find.text('Credit book against cash'));
  await typeInto(tester, 'Date in the record', '2026-12-20');
  await typeInto(tester, 'Customer, as written in the record', 'Lata');
  await typeInto(tester, 'Amount (₹)', '300');
  await tap(tester, find.text('Add line'));
  expect(find.text('Lata · ₹300.00'), findsOneWidget);
  await back(tester);

  // Result
  await tap(tester, find.text('Result'));
  expect(find.textContaining('DRAFT'), findsWidgets);
  expect(find.text('Short by ₹1,200.00 at cost, on 1 of the 2 items counted.'), findsOneWidget);
  await reveal(tester, find.textContaining('hold 90% of the book stock value'));
  expect(find.textContaining('hold 90% of the book stock value'), findsOneWidget);
  await reveal(tester, find.textContaining('Surplus found: ₹550.00'));
  expect(find.textContaining('Surplus found: ₹550.00'), findsOneWidget);
  await reveal(tester, find.textContaining('Marked repaid in the credit book, but no money for it'));
  expect(find.textContaining('Marked repaid in the credit book, but no money for it'), findsOneWidget);
  await tap(tester, find.text('Finish and file this check'));
  await tap(tester, find.text('Finish'));

  await tap(tester, find.text('History'));
  expect(find.textContaining('Short by ₹1,200.00'), findsOneWidget);
  await tap(tester, find.textContaining('Short by ₹1,200.00'));
  await reveal(tester, find.textContaining('cannot be edited'));
  expect(find.textContaining('cannot be edited'), findsOneWidget);
  expect(find.text('Finish and file this check'), findsNothing);
  await back(tester);
  await tap(tester, find.text('About'));
  await reveal(tester, find.textContaining('It is not a full stock-take'));
  expect(find.textContaining('It is not a full stock-take'), findsOneWidget);
}

void main() {
  testWidgets('the whole job on a 390 × 844 phone', (tester) async {
    final s = await pump(tester);
    expect(find.text('Start a check'), findsOneWidget);
    await wholeJob(tester);
    expect(s.data.finished.single.spot.shortageMinor, -120000);
    expect(s.data.draft, isNull);
  });

  testWidgets('the whole job again at text scale 1.3, dark theme', (tester) async {
    await pump(tester, textScale: 1.3, dark: true);
    await wholeJob(tester);
  });

  testWidgets('a finished check is still there after a restart', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await pump(tester, store: Store(Repository(prefs)));
    await wholeJob(tester);
    await tester.pumpWidget(const SizedBox());
    final again = await pump(tester, store: Store(Repository(prefs)));
    expect(again.data.finished, hasLength(1));
    expect(again.data.items.map((i) => i.unit), [Unit.pcs, Unit.pcs, Unit.kg]);
    await tap(tester, find.text('History'));
    expect(find.textContaining('Short by ₹1,200.00'), findsOneWidget);
  });

  testWidgets('damaged saved data stops the app and is never overwritten', (tester) async {
    SharedPreferences.setMockInitialValues({Repository.key: '{"format":"shrink-check-v1","items":[{"id":'});
    final prefs = await SharedPreferences.getInstance();
    final s = await pump(tester, store: Store(Repository(prefs)));
    expect(find.text('Saved data cannot be read'), findsOneWidget);
    expect(find.text('Check'), findsNothing);
    expect(await s.apply((d) => d.setCurrency(Currency.inr)), contains('could not be read'));
    expect(prefs.getString(Repository.key), startsWith('{"format"'));
    await tap(tester, find.text('Set it aside and start empty'));
    expect(find.text('Start a check'), findsOneWidget);
    expect(prefs.getString(Repository.key), isNull);
    expect(prefs.getKeys().where((k) => k.startsWith(Repository.setAsideKey)), hasLength(1));
  });

  testWidgets('an empty saved string is refused, not read as a fresh start', (tester) async {
    SharedPreferences.setMockInitialValues({Repository.key: ''});
    await pump(tester, store: Store(Repository(await SharedPreferences.getInstance())));
    expect(find.text('Saved data cannot be read'), findsOneWidget);
  });
}
