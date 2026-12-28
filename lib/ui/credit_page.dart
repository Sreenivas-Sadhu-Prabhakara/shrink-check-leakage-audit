import 'package:flutter/material.dart';

import '../domain/credit_check.dart';
import '../domain/model.dart';
import 'common.dart';

/// Step 3: copy credit lines from both records for the same days.
class CreditPage extends StatefulWidget {
  const CreditPage({super.key});

  @override
  State<CreditPage> createState() => _CreditPageState();
}

class _CreditPageState extends State<CreditPage> {
  Side _side = Side.creditBook;
  Kind _kind = Kind.repayment;
  final _day = TextEditingController();
  final _who = TextEditingController();
  int? _amount;
  int _formKey = 0; // bumps to clear the amount field after each add

  @override
  void dispose() {
    _day.dispose();
    _who.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = StoreScope.of(context).data.draft;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This check is no longer in progress.')),
      );
    }
    final cur = d.currency;
    final day = parseDay(_day.text);
    final dayError = _day.text.trim().isEmpty || day != null ? null : 'Write the date as YYYY-MM-DD, e.g. 2026-12-28';
    final canAdd = day != null && _who.text.trim().isNotEmpty && (_amount ?? 0) > 0;
    final names = {for (final e in d.entries) e.key: e.customer};
    return Scaffold(
      appBar: AppBar(title: const Text('Credit against cash')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'Copy, for the same days, every credit line from both records: the credit book (khata / listahan), '
            'and the bills and cash book (or POS). Each line on one side should have a partner on the other.',
          ),
          const SizedBox(height: 12),
          Text('Days apart a pair may be (0 = same day only)', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('0')),
              ButtonSegment(value: 1, label: Text('1')),
              ButtonSegment(value: 2, label: Text('2')),
              ButtonSegment(value: 3, label: Text('3')),
            ],
            selected: {d.windowDays},
            onSelectionChanged: (s) => act(context, (x) => x.setWindow(s.first)),
          ),
          const Divider(height: 32),
          Text('Add a line', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text('Copied from', style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in Side.values)
                ChoiceChip(label: Text(s.label), selected: _side == s, onSelected: (_) => setState(() => _side = s)),
            ],
          ),
          const SizedBox(height: 8),
          Text('The line records', style: Theme.of(context).textTheme.titleSmall),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in Kind.values)
                ChoiceChip(label: Text(k.label), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _day,
                  decoration: InputDecoration(
                    labelText: 'Date in the record',
                    hintText: 'YYYY-MM-DD',
                    errorText: dayError,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  // "today" is read when tapped, never when the page was opened
                  onPressed: () => setState(() => _day.text = formatDay(DateTime.now())),
                  child: const Text('Today'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _who,
            decoration: const InputDecoration(labelText: 'Customer, as written in the record'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          NumberField(
            key: ValueKey('amount-$_formKey'),
            label: 'Amount (${cur.symbol})',
            initial: '',
            parse: cur.parse,
            onChanged: (v) => setState(() => _amount = v),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: !canAdd
                ? null
                : () async {
                    final e = CreditEntry(
                      id: StoreScope.read(context).newId('e'),
                      side: _side,
                      kind: _kind,
                      day: day,
                      customer: _who.text.trim(),
                      amountMinor: _amount!,
                    );
                    if (await act(context, (x) => x.addEntry(e))) {
                      setState(() {
                        _who.clear();
                        _amount = null;
                        _formKey++;
                      });
                    }
                  },
            child: const Text('Add line'),
          ),
          if (_who.text.trim().isNotEmpty)
            for (final n in names.entries)
              if (n.key != normaliseName(_who.text) && looksAlike(n.key, normaliseName(_who.text)))
                Notice('Already entered as "${n.value}". If it is the same person, write it the same way.', warn: true),
          const Divider(height: 32),
          for (final s in Side.values) ...[
            Text(s.label, style: Theme.of(context).textTheme.titleMedium),
            if (!d.entries.any((e) => e.side == s)) const Text('No lines yet.'),
            for (final e in d.entries.where((e) => e.side == s))
              Card(
                child: ListTile(
                  title: Text('${e.customer} · ${cur.format(e.amountMinor)}'),
                  subtitle: Text('${formatDay(e.day)} · ${e.kind.label}'),
                  trailing: IconButton(
                    tooltip: 'Remove this line',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => act(context, (x) => x.removeEntry(e.id)),
                  ),
                ),
              ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
