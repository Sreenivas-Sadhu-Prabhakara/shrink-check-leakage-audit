import 'package:flutter/material.dart';

import '../domain/model.dart';
import '../domain/numbers.dart';
import 'common.dart';

/// The shop's list of items worth counting, each with its cost price.
class ItemsScreen extends StatelessWidget {
  const ItemsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final data = StoreScope.of(context).data;
    final cur = data.currency;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
      children: [
        Text('Currency', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<Currency>(
          emptySelectionAllowed: true,
          segments: const [
            ButtonSegment(value: Currency.inr, label: Text('₹ INR')),
            ButtonSegment(value: Currency.php, label: Text('₱ PHP')),
          ],
          selected: {?cur},
          onSelectionChanged: data.items.isEmpty
              ? (s) => s.isEmpty ? null : act(context, (d) => d.setCurrency(s.first))
              : null,
        ),
        if (data.items.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Fixed once the first item has a cost, so no amount can change currency.'),
          ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: cur == null ? null : () => showItemSheet(context, null),
          icon: const Icon(Icons.add),
          label: const Text('Add an item'),
        ),
        if (cur == null) const Notice('Choose the currency first.'),
        const SizedBox(height: 8),
        if (data.items.isEmpty && cur != null)
          const Notice(
            'No items yet. Add the goods that hold the most money on your shelves: '
            'branded oil, ghee, cigarettes, phone credit cards, baby milk. A dozen is plenty.',
          ),
        for (final it in data.items)
          Card(
            child: ListTile(
              title: Text(it.name),
              subtitle: Text('${cur!.format(it.costMinor)} cost per ${it.unit.code}'),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => showItemSheet(context, it),
            ),
          ),
      ],
    );
  }
}

Future<void> showItemSheet(BuildContext context, Item? existing) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: _ItemForm(existing: existing),
  ),
);

class _ItemForm extends StatefulWidget {
  const _ItemForm({required this.existing});
  final Item? existing;

  @override
  State<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends State<_ItemForm> {
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late Unit _unit = widget.existing?.unit ?? Unit.pcs;
  late int? _cost = widget.existing?.costMinor;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = StoreScope.of(context).data;
    final cur = data.currency!;
    final alike = _name.text.trim().isEmpty ? <Item>[] : data.lookAlikes(_name.text, exceptId: widget.existing?.id);
    final ex = widget.existing;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(ex == null ? 'New item' : 'Edit item', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'Name', hintText: 'e.g. Sunflower oil 1L pouch'),
            onChanged: (_) => setState(() {}),
          ),
          if (alike.isNotEmpty)
            Notice(
              'Looks like ${alike.map((i) => '"${i.name}"').join(', ')}, already in the list. '
              'Two names for one thing would split its stock in two.',
              warn: true,
            ),
          const SizedBox(height: 12),
          Text('Counted in', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final u in Unit.values)
                ChoiceChip(label: Text(u.label), selected: _unit == u, onSelected: (_) => setState(() => _unit = u)),
            ],
          ),
          if (ex != null && _unit != ex.unit)
            const Notice(
              'Changing the unit clears this item’s book figure and count in the check in progress.',
              warn: true,
            ),
          const SizedBox(height: 12),
          NumberField(
            label: 'Cost price per ${_unit.code} (${cur.symbol})',
            hint: 'what you paid, not the selling price',
            initial: ex == null ? '' : formatFixed(ex.costMinor, 2, cur.grouping),
            parse: cur.parse,
            onChanged: (v) => setState(() => _cost = v),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _cost == null || _cost == 0 || _name.text.trim().isEmpty
                ? null
                : () async {
                    final store = StoreScope.read(context);
                    final id = ex?.id ?? store.newId('i');
                    final ok = await act(
                      context,
                      (d) => ex == null
                          ? d.addItem(id, _name.text, _unit, _cost!)
                          : d.editItem(id, _name.text, _unit, _cost!),
                    );
                    if (ok && context.mounted) Navigator.of(context).pop();
                  },
            child: Text(ex == null ? 'Add to the list' : 'Save changes'),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
          if (ex != null) ...[
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () async {
                final ok = await act(context, (d) => d.removeItem(ex.id));
                if (ok && context.mounted) Navigator.of(context).pop();
              },
              child: const Text('Remove from the list'),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Finished checks keep their own copy of the name and cost; changing or removing it here does not alter them.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Used by the check screens to read a typed quantity for one item.
String qtyText(int? milli, Unit u, Grouping g) => milli == null ? '' : formatFixed(milli, 3, g, trim: true);
