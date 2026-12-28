# Shrink Check: leakage audit

A guided ten-minute spot count for a small shop that cannot close for a full stock-take.
Count the few items that hold most of the stock value, compare each count with the books,
and match the credit book against the bills-and-cash book line by line. It flags
**shrinkage** (stock short against the books, valued at cost) and **credit entries that do
not reconcile to cash**.

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/), open-source
software for micro and small businesses in India and the Philippines. Explainer page:
[docs/index.html](docs/index.html).

## What it does

- **Ranks your stock by book value.** You list the items worth watching, with cost price per
  unit (pieces, kg, litres or metres). For a check you type the on-hand quantity your books
  show. The app ranks items by quantity × cost and picks the top *N*. Items with no book
  figure cannot be ranked, and the app says so. Picking again after counting has started is refused,
  naming the items, if it would drop one that already has a count typed in.
- **Blind count.** The count screen does not show the book figures. A line left blank is
  *not counted*. It is never read as zero.
- **Compares each count with the books.** Expected = book − sold since the book figure.
  Difference = counted − expected, valued at cost. Shortages and surpluses are totalled
  **separately** and never netted.
- **States its coverage every time.** Every result says what share of the entered book value
  was counted and how many items were not, and that nothing is extrapolated. A clean result
  reads "No shortage in the 3 items counted". It never says "no leakage".
- **Matches credit against cash.** Lines copied from the credit book (khata / listahan) and
  from the bills and cash book are paired one-to-one: same kind (goods on credit, or credit
  paid back), same customer ignoring case, spaces and punctuation, same amount to the paisa,
  dates within 0–3 days as you choose. Each line without a partner is named, with what it may
  mean. Names spelt slightly differently are shown beside each other as *possible partners*
  and are never paired on their own.
- **Files a check read-only.** Finish moves the check to History with its own copy of every
  name, unit and cost, so a later price change cannot rewrite an old result. A finished
  check has no edit path. A book figure changed after the count started is kept but marked.
- **Copies out** a text report and a CSV of the item lines to the clipboard.

## Who it's for

Owners of kirana, sari-sari and general stores who leave staff at the counter, sell on
credit, suspect leakage, and cannot shut for a day to count everything.

## The named rules it implements

No statute or regulation governs this check. The catalog entry lists the regulation as
"None material (internal controls tool)", and the app has no tax rule, rate, form or deadline
built in. The conventions it does follow are its own, and each one is tested:

| Rule | Where | Source |
| --- | --- | --- |
| Differences are valued at the cost price you enter, not at selling price | `lib/domain/spot_count.dart` | This tool's own convention, stated in the app and on every report |
| Each line is rounded once, half away from zero, to a whole paisa or centavo. Totals are sums of rounded lines | `lib/domain/numbers.dart` `mulDivRound` | This tool's own convention |
| Shortages and surpluses are never netted | `SpotResult` | This tool's own convention |
| The share of book value counted is rounded down, so it never reads as 100% while anything is left uncounted | `shareBp` in `lib/domain/numbers.dart` | This tool's own convention |
| A credit line pairs with at most one line on the other side | `reconcile` in `lib/domain/credit_check.dart` | This tool's own convention |
| Text and CSV export | `lib/domain/report.dart` | This tool's own working layout. Not any prescribed form |

No web lookups were needed or made for this tool, because it prints no external rule.

## Install and run

Flutter 3.44 or newer (Dart 3.12). The repository holds the app's code, not generated
platform folders, so create them once:

```sh
flutter create --platforms=android,ios .
flutter pub get
flutter run                  # on a connected phone or emulator

flutter test                 # numbers, valuation, matching, storage, and the whole job through the UI
flutter analyze
```

Dependencies: `shared_preferences`, to keep data on the phone between launches. That is the
only one.

## How it is put together

```
lib/domain/    pure Dart, no Flutter import (a test enforces it)
  numbers.dart      strict parsing of typed numbers, exact integer arithmetic, formatting
  model.dart        currency, units, items, name matching, strict JSON readers
  spot_count.dart   ranking, per-line comparison, totals and coverage
  credit_check.dart credit-book vs cash-book pairing and what an unpaired line means
  book.dart         the stored document and every rule about how it may change
  report.dart       text and CSV export
lib/data/      shared_preferences storage; refuses a damaged document
lib/ui/        screens
```

## Scope and accuracy

What it does **not** do:

- It is **not a full stock-take**. A clean spot check says nothing about the items not counted.
- It does not say who took anything, or why. A wrong book figure, an unrecorded delivery,
  breakage and theft all show the same way, as a difference.
- It does not keep your stock register or your credit book. You type figures in from them. A
  wrong book figure gives a wrong difference.
- It cannot stop the person counting from opening the book-figure screen. The blind count is a
  procedure the app supports, not a lock.
- The credit match only covers the lines you enter. A line just outside the days you copied
  will show as unpaired. The date gap setting helps, but only up to 3 days.
- Corrections: a finished check cannot be edited or deleted in the app. Run a new check. There is
  no "delete everything" button. Clearing the app's data in the phone's settings removes all of it.

How the numbers are kept honest:

- Money is an `int` of paise or centavos. Quantities are an `int` of thousandths of a unit.
  No `double` is used anywhere in the arithmetic. Products use `BigInt` so they stay exact on
  every platform.
- A typed comma is accepted only as a well-formed thousands separator, in Indian `1,00,000` or
  international `100,000` grouping. `1,5`, `80,50` and `1,00,00` are refused with a message,
  never read as 15, 8,050 or 10,000. Pieces must be whole numbers.
- A field with a typo reports "no value", so the previous number is never kept quietly behind
  an error message.
- A difference worth under one paisa is still reported as a difference in quantity, with a note
  that its value rounds to zero.
- The item list refuses a second item whose name matches one already there once case, spaces
  and punctuation are ignored, and shows look-alikes as you type. The currency is fixed once the
  first item has a cost. Changing an item's unit clears its figures in the check in progress,
  and the app says so.
- If the saved data cannot be read (empty, cut off, or not this app's format), the app stops.
  It offers to copy the data out and set it aside. It never opens a damaged file as an empty
  one, and never saves over it.

Privacy: everything stays in this app's own storage on one phone. Anyone who can unlock the
phone and open the app can read it, and so can anyone with a backup of the phone's app data.
There is no account, server, sync, analytics or backup, and no network call anywhere in
`lib/` (a test enforces this). Copied reports contain item names and customer names. Treat
them like the credit book itself.

Not verified: the app has not been built or run as an Android or iOS app. Its tests run under
`flutter test`, and the hand check was done on a throwaway web build in a desktop browser.

## License

MIT. See [LICENSE](LICENSE).
