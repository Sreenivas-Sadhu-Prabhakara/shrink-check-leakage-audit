import 'package:flutter/material.dart';

import '../domain/numbers.dart';
import '../domain/spot_count.dart';
import 'common.dart';
import 'items_screen.dart';

/// Step 1: what the books say, and which items to count.
class BookPage extends StatefulWidget {
  const BookPage({super.key});

  @override
  State<BookPage> createState() => _BookPageState();
}

class _BookPageState extends State<BookPage> {
  int _n = 10;

  @override
  Widget build(BuildContext context) {
    final d = StoreScope.of(context).data.draft;
    if (d == null) return const _Gone();
    final cur = d.currency;
    final g = cur.grouping;
    final ranked = topByBookValue(d.lines, d.lines.length);
    final total = d.spot.totalBookMinor;
    final sel = d.lines.where((l) => l.selected);
    final selValue = sel.fold(0, (a, l) => a + (l.bookValueMinor ?? 0));
    return Scaffold(
      appBar: AppBar(title: const Text('Book figures')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Type what your stock register, POS or purchase-and-sales book says is on hand right now, '
            'for every item you can. Leave an item blank if you do not know: blank is "no figure", not zero.',
          ),
          if (d.countStartedAt != null)
            const Notice(
              'The count has started. A book figure changed now is kept, but marked on the result.',
              warn: true,
            ),
          for (final l in d.lines)
            Card(
              key: ValueKey('book-${l.itemId}-${l.unit.code}'),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(l.name, style: Theme.of(context).textTheme.titleMedium)),
                        if (ranked.contains(l.itemId)) Text('#${ranked.indexOf(l.itemId) + 1} by value'),
                      ],
                    ),
                    Text(
                      '${cur.format(l.costMinor)} per ${l.unit.code}'
                      '${l.bookValueMinor == null ? ' · no book figure: not ranked' : ' · book value ${cur.format(l.bookValueMinor!)}'}',
                    ),
                    const SizedBox(height: 8),
                    NumberField(
                      label: 'On hand per the books',
                      suffix: l.unit.code,
                      hint: l.unit.decimals == 0 ? 'e.g. 24' : 'e.g. 12.5',
                      initial: qtyText(l.bookMilli, l.unit, g),
                      parse: l.unit.parse,
                      onChanged: (v) => act(context, (x) => x.setBook(l.itemId, v)),
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: l.selected,
                      title: const Text('Count this one'),
                      onChanged: (v) => act(context, (x) => x.setSelected(l.itemId, v ?? false)),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text('Choose what to count', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 110,
                child: NumberField(
                  label: 'How many',
                  initial: '$_n',
                  parse: (s) => parseFixed(s, 0, max: 500),
                  onChanged: (v) => setState(() => _n = v ?? 0),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _n < 1 ? null : () => act(context, (x) => x.pickTop(_n)),
                  child: const Text('Pick the top items by value'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            total == 0
                ? 'No book value entered yet, so nothing can be ranked.'
                : '${sel.length} chosen, holding ${cur.format(selValue)} of ${cur.format(total)} book value '
                      '(${formatFixed(mulDivRound(selValue, 10000, total), 2, Grouping.western, trim: true)}%). '
                      'Value = book quantity × cost price.',
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

/// Step 2: the count. The book figures are not on this screen, so the
/// person counting cannot simply find the number they expect to find.
class CountPage extends StatelessWidget {
  const CountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final d = StoreScope.of(context).data.draft;
    if (d == null) return const _Gone();
    final g = d.currency.grouping;
    final sel = d.lines.where((l) => l.selected).toList();
    final started = d.countStartedAt;
    final done = sel.where((l) => l.countedMilli != null).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Count')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Notice(
            'Book figures are hidden here on purpose. Count what is on the shelf, in the back and in the '
            'window. Leave a line blank if you did not count it: blank is "not counted", never zero.',
          ),
          const Notice(
            'Sales and deliveries during the count make a false difference. Stop selling these items while '
            'you count, or write what was sold since the book figure was read.',
            icon: Icons.warning_amber,
          ),
          if (sel.isEmpty) const Notice('No items chosen yet. Choose them in step 1.', warn: true),
          if (started == null && sel.isNotEmpty)
            FilledButton.icon(
              onPressed: () => act(context, (x) => x.startCount(DateTime.now())),
              icon: const Icon(Icons.timer_outlined),
              label: Text('Start counting ${sel.length} item${sel.length == 1 ? '' : 's'}'),
            ),
          if (started != null) ...[
            Text(
              'Started ${timeOfDay(started)} · aim to finish by '
              '${timeOfDay(started.add(Duration(minutes: sel.length < 10 ? 10 : sel.length)))} · $done of ${sel.length} counted',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final l in sel)
              Card(
                key: ValueKey('count-${l.itemId}-${l.unit.code}'),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l.name, style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      NumberField(
                        label: 'Counted',
                        suffix: l.unit.code,
                        initial: qtyText(l.countedMilli, l.unit, g),
                        parse: l.unit.parse,
                        onChanged: (v) => act(context, (x) => x.setCounted(l.itemId, v)),
                      ),
                      const SizedBox(height: 8),
                      NumberField(
                        label: 'Sold since the book figure (optional)',
                        suffix: l.unit.code,
                        initial: qtyText(l.soldSinceMilli, l.unit, g),
                        parse: l.unit.parse,
                        onChanged: (v) => act(context, (x) => x.setSoldSince(l.itemId, v)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _Gone extends StatelessWidget {
  const _Gone();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: const Padding(padding: EdgeInsets.all(16), child: Text('This check is no longer in progress.')),
  );
}
