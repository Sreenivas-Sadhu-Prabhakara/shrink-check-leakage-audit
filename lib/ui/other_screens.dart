import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'check_screen.dart';
import 'common.dart';
import 'result_page.dart';

/// Finished checks, newest first. Read-only.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final f = StoreScope.of(context).data.finished;
    if (f.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text('No finished checks yet. A check appears here when you press Finish on its result.'),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (var i = f.length - 1; i >= 0; i--)
          Card(
            child: ListTile(
              title: Text(formatDayTime(f[i].finishedAt!)),
              subtitle: Text('${f[i].spot.headline(f[i].currency)}\n${f[i].credit.headline()}'),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ResultPage(finishedIndex: i))),
            ),
          ),
      ],
    );
  }
}

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Shrink Check', style: t.titleLarge),
        const Text(
          'A spot count of your highest-value stock and a credit-book-to-cash match, for shops that '
          'cannot close for a full stock-take. Part of Open MSME, free and open source (MIT).',
        ),
        if (!store.isPersistent)
          const Notice('This phone would not give the app storage. Nothing you type will be kept.', warn: true),
        const SizedBox(height: 16),
        Text('Where your data is', style: t.titleMedium),
        const Text(
          'Only on this phone, in this app’s own storage. Anyone who can unlock the phone and open the app '
          'can read it. There is no account, no server, no sync and no backup: if the phone is lost or the app is '
          'removed, the checks go with it. Copy a report out from its result page to keep it.',
        ),
        const SizedBox(height: 16),
        Text('What it does not do', style: t.titleMedium),
        const Text(
          '• It is not a full stock-take. A clean spot check says nothing about items not counted.\n'
          '• It does not say who took anything, or why stock is short. Wrong book figures, unrecorded '
          'deliveries and breakage all show up as differences too.\n'
          '• It values differences at the cost price you typed, not at selling price, and does not estimate '
          'a whole-shop figure.\n'
          '• It does not keep your stock register or credit book. You type the figures in from them.\n'
          '• No rule, rate or law is built in. This is an internal check for the owner, not a filing.',
        ),
        const SizedBox(height: 16),
        Text('Related Open MSME tools', style: t.titleMedium),
        const Text(
          'BoliKhata (voice credit ledger) and Sari-sari Utang ledger keep the credit book; '
          'Din-Close keeps the daily cash tally; Khatam predicts reorders. '
          'All at sreenivas-sadhu-prabhakara.github.io/openmsme',
        ),
      ],
    );
  }
}

/// Shown instead of the app when the saved data cannot be read.
class DamagedScreen extends StatelessWidget {
  const DamagedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved data cannot be read')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Notice(
            'The data saved on this phone is damaged (${store.damagedWhy}). Nothing has been changed and '
            'nothing will be saved over it.',
            warn: true,
          ),
          const Text(
            'Copy it out first and keep it, so it can be repaired by hand. Then you can set it aside '
            'and start with an empty app; the damaged copy is kept on the phone, not deleted.',
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.copy),
            label: const Text('Copy the damaged data'),
            onPressed: () => Clipboard.setData(ClipboardData(text: store.damagedRaw ?? '')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () async {
              final ok = await store.setAsideDamaged();
              if (!ok && context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('The phone would not store the set-aside copy.')));
              }
            },
            child: const Text('Set it aside and start empty'),
          ),
        ],
      ),
    );
  }
}
