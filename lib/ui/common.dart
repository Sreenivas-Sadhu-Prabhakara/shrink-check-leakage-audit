import 'package:flutter/material.dart';

import '../data/store.dart';
import '../domain/book.dart';
import '../domain/numbers.dart';

/// Hands the store down the tree and rebuilds what depends on it.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({required Store super.notifier, required super.child, super.key});

  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static Store read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

/// Applies a change and shows whatever the store has to say about it.
Future<bool> act(BuildContext context, Outcome Function(AppData) change) async {
  final store = StoreScope.read(context);
  final before = store.data;
  final msg = await store.apply(change);
  if (msg != null && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }
  return !identical(before, store.data);
}

/// A tinted box for something the owner must not miss.
class Notice extends StatelessWidget {
  const Notice(this.text, {this.icon = Icons.info_outline, this.warn = false, super.key});
  final String text;
  final IconData icon;
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warn ? s.errorContainer : s.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: warn ? s.onErrorContainer : s.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: TextStyle(color: warn ? s.onErrorContainer : s.onSecondaryContainer)),
          ),
        ],
      ),
    );
  }
}

/// A number field that reports a value only when it reads cleanly.
///
/// Blank reports null. A typo also reports null — the old value is dropped,
/// never kept behind an error message — and the field says what is wrong.
class NumberField extends StatefulWidget {
  const NumberField({
    required this.label,
    required this.initial,
    required this.parse,
    required this.onChanged,
    this.hint,
    this.suffix,
    super.key,
  });

  final String label;
  final String initial;
  final String? hint;
  final String? suffix;
  final Parsed Function(String) parse;
  final ValueChanged<int?> onChanged;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  late final TextEditingController _c = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.parse(widget.initial).error;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: widget.label,
      hintText: widget.hint,
      suffixText: widget.suffix,
      errorText: _error,
      errorMaxLines: 4,
    ),
    onChanged: (s) {
      final p = widget.parse(s);
      setState(() => _error = p.error);
      widget.onChanged(p.value);
    },
  );
}

String timeOfDay(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
