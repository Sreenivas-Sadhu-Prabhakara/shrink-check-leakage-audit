import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/book.dart';
import '../domain/credit_check.dart';
import '../domain/report.dart';
import '../domain/spot_count.dart';
import 'check_screen.dart';
import 'common.dart';

/// The result of a check: the draft's ([finishedIndex] null) or a finished
/// one's, read-only.
class ResultPage extends StatelessWidget {
  const ResultPage({required this.finishedIndex, super.key});
  final int? finishedIndex;

  @override
  Widget build(BuildContext context) {
    final data = StoreScope.of(context).data;
    final c = finishedIndex == null ? data.draft : data.finished[finishedIndex!];
    if (c == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This check is no longer in progress.')),
      );
    }
    final isDraft = c.finishedAt == null;
    return Scaffold(
      appBar: AppBar(title: Text(isDraft ? 'Result (draft)' : 'Check of ${formatDayTime(c.finishedAt!)}')),
      body: ResultBody(check: c),
    );
  }
}

class ResultBody extends StatelessWidget {
  const ResultBody({required this.check, super.key});
  final Check check;

  @override
  Widget build(BuildContext context) {
    final c = check;
    final cur = c.currency;
    final spot = c.spot;
    final credit = c.credit;
    final t = Theme.of(context).textTheme;
    final s = Theme.of(context).colorScheme;
    final isDraft = c.finishedAt == null;
    final g = cur.grouping;

    Widget lineCard(LineResult r) {
      final l = r.line;
      String q(int? m) => m == null ? '—' : l.unit.format(m, g);
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l.name, style: t.titleMedium),
              Text('${cur.format(l.costMinor)} per ${l.unit.code} (cost)'),
              const SizedBox(height: 4),
              Text('Book ${q(l.bookMilli)} − sold since ${q(l.soldSinceMilli ?? 0)} = expected ${q(r.expectedMilli)}'),
              Text('Counted ${q(l.countedMilli)}'),
              const SizedBox(height: 4),
              Text(
                describe(r, c),
                style: t.bodyLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: r.status == LineStatus.shortage ? s.error : null,
                ),
              ),
              if (l.bookChangedAfterCount)
                const Notice('The book figure was changed after the count started.', warn: true),
            ],
          ),
        ),
      );
    }

    List<Widget> section(String title, LineStatus st) {
      final rs = spot.withStatus(st).toList();
      if (rs.isEmpty) return const [];
      return [const SizedBox(height: 12), Text(title, style: t.titleMedium), for (final r in rs) lineCard(r)];
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (isDraft) const Notice('DRAFT. Nothing here is final until you press Finish.', icon: Icons.edit_note),
        Text(spot.headline(cur), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(spot.coverageNote(cur)),
        if (spot.surplusMinor > 0)
          Notice(
            'Surplus found: ${cur.format(spot.surplusMinor)} at cost. Kept apart: a surplus on one item '
            'does not cancel a shortage on another.',
          ),
        if (spot.noBookFigure.isNotEmpty) Text('No book figure: ${spot.noBookFigure.join(', ')}.'),
        ...section('Short', LineStatus.shortage),
        ...section('Over', LineStatus.surplus),
        ...section('Could not be judged', LineStatus.cannotJudge),
        ...section('Chosen but not counted', LineStatus.notCounted),
        ...section('Count matches the book', LineStatus.match),
        const Divider(height: 32),
        Text('Credit entries against cash', style: t.titleLarge),
        const SizedBox(height: 6),
        Text(credit.headline(), style: t.titleMedium),
        if (!credit.notDone)
          Text(
            '${credit.matched.length} paired · dates up to ${c.windowDays} day${c.windowDays == 1 ? '' : 's'} apart allowed · '
            'customer names compared ignoring case, spaces and punctuation.',
          ),
        for (final (side, kind) in [
          (Side.creditBook, Kind.repayment),
          (Side.cashBook, Kind.creditSale),
          (Side.creditBook, Kind.creditSale),
          (Side.cashBook, Kind.repayment),
        ])
          if (credit.total(side, kind) > 0)
            Text(
              '${kind.label}, only in the ${side.label}: ${cur.format(credit.total(side, kind))}',
              style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
        for (final u in credit.unmatched)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('${u.entry.customer} · ${cur.format(u.entry.amountMinor)}', style: t.titleMedium),
                  Text('${formatDay(u.entry.day)} · ${u.entry.kind.label} · only in the ${u.entry.side.label}'),
                  const SizedBox(height: 4),
                  Text(u.meaning, style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700)),
                  for (final la in u.lookAlikes)
                    Text(
                      'Possible partner: ${formatDay(la.entry.day)} ${la.entry.customer} '
                      '${cur.format(la.entry.amountMinor)} (${la.why}). Not paired automatically.',
                    ),
                ],
              ),
            ),
          ),
        const Divider(height: 32),
        const Text(
          'This check is only as good as the figures typed in. It does not say who took anything, '
          'and it says nothing about items that were not counted.',
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.copy),
          label: const Text('Copy report as text'),
          onPressed: () => _copy(context, textReport(c), 'Report copied. Paste it into a note or message to keep it.'),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.table_chart_outlined),
          label: const Text('Copy item lines as CSV'),
          onPressed: () => _copy(context, csvReport(c), 'CSV copied.'),
        ),
        if (isDraft) ...[
          const SizedBox(height: 16),
          FilledButton(onPressed: () => _finish(context), child: const Text('Finish and file this check')),
          const SizedBox(height: 8),
          TextButton(onPressed: () => _discard(context), child: const Text('Discard this check')),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('A finished check cannot be edited. If something was typed wrong, run a new check.'),
          ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, String text, String msg) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _finish(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finish this check?'),
        content: const Text('It goes to History exactly as it is now and can no longer be changed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Finish')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (await act(context, (d) => d.finish(DateTime.now())) && context.mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }

  Future<void> _discard(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Discard this check?'),
        content: const Text('Its book figures, counts and credit lines are deleted. The item list stays.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Discard')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (await act(context, (d) => d.discardDraft()) && context.mounted) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
  }
}
