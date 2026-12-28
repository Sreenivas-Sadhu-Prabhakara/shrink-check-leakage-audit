import 'package:flutter/material.dart';

import '../domain/numbers.dart';
import 'common.dart';
import 'count_pages.dart';
import 'credit_page.dart';
import 'result_page.dart';

/// The check in progress, as four steps.
class CheckScreen extends StatelessWidget {
  const CheckScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = StoreScope.of(context).data;
    final d = data.draft;
    if (d == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('A ten-minute spot check', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Instead of counting the whole shop, count the few items that hold most of the money, '
            'and compare each count with what your books say should be there. Then match the credit book '
            'against the bills and cash book, line by line.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: data.items.isEmpty
                ? null
                : () => act(context, (x) => x.startCheck(StoreScope.read(context).newId('c'), DateTime.now())),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start a check'),
          ),
          if (data.items.isEmpty) const Notice('Add your items on the Items tab first.'),
          if (data.finished.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${data.finished.length} finished check${data.finished.length == 1 ? '' : 's'} on the History tab.',
              ),
            ),
        ],
      );
    }
    final cur = d.currency;
    final sel = d.lines.where((l) => l.selected).toList();
    final withBook = d.lines.where((l) => l.bookMilli != null).length;
    final counted = sel.where((l) => l.countedMilli != null).length;
    final spot = d.spot;
    final selectedBook = sel.fold(0, (a, l) => a + (l.bookValueMinor ?? 0));
    final bp = spot.totalBookMinor == 0 ? null : mulDivRound(selectedBook, 10000, spot.totalBookMinor);
    Widget step(int n, String title, String status, Widget page) => Card(
      child: ListTile(
        leading: CircleAvatar(child: Text('$n')),
        title: Text(title),
        subtitle: Text(status),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page)),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Check started ${formatDayTime(d.createdAt)}', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        step(
          1,
          'Book figures and what to count',
          '$withBook of ${d.lines.length} items have a book figure · ${sel.length} chosen'
              '${bp == null ? '' : ' · ${formatFixed(bp, 2, Grouping.western, trim: true)}% of book value'}',
          const BookPage(),
        ),
        step(
          2,
          'Count, blind',
          d.countStartedAt == null
              ? 'Not started'
              : '$counted of ${sel.length} counted · started ${timeOfDay(d.countStartedAt!)}',
          const CountPage(),
        ),
        step(
          3,
          'Credit book against cash',
          '${d.entries.length} line${d.entries.length == 1 ? '' : 's'} entered',
          const CreditPage(),
        ),
        step(4, 'Result', spot.headline(cur), const ResultPage(finishedIndex: null)),
      ],
    );
  }
}

String formatDayTime(DateTime t) =>
    '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')} ${timeOfDay(t)}';
