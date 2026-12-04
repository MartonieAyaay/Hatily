import 'package:flutter/material.dart';

/// Common choices; people can add their own (e.g. "PayPal").
const defaultPaymentMethods = ['Cash', 'GCash', 'Maya', 'Bank transfer', 'Card'];

/// Checkboxes for the ways a session can be paid, plus "add another".
class PaymentMethodsPicker extends StatefulWidget {
  final List<String> initial;
  final ValueChanged<List<String>> onChanged;

  const PaymentMethodsPicker({super.key, required this.initial, required this.onChanged});

  @override
  State<PaymentMethodsPicker> createState() => _PaymentMethodsPickerState();
}

class _PaymentMethodsPickerState extends State<PaymentMethodsPicker> {
  late final List<String> _options = [
    ...defaultPaymentMethods,
    for (final m in widget.initial)
      if (!defaultPaymentMethods.contains(m)) m,
  ];
  late final Set<String> _selected = {...widget.initial};
  final _other = TextEditingController();

  void _toggle(String m, bool on) {
    setState(() => on ? _selected.add(m) : _selected.remove(m));
    widget.onChanged([
      for (final o in _options)
        if (_selected.contains(o)) o,
    ]);
  }

  void _addOther() {
    final m = _other.text.trim();
    if (m.isEmpty) return;
    _other.clear();
    if (!_options.contains(m)) setState(() => _options.add(m));
    _toggle(m, true);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final m in _options)
          CheckboxListTile(
            value: _selected.contains(m),
            onChanged: (v) => _toggle(m, v ?? false),
            title: Text(m),
            dense: false,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
          ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _other,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Another way', hintText: 'e.g. PayPal', isDense: true),
                onSubmitted: (_) => _addOther(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Add this way to pay',
              onPressed: _addOther,
              icon: const Icon(Icons.add_rounded),
            ),
          ],
        ),
      ],
    );
  }
}

/// Dialog for changing a session's payment options. Returns null if cancelled.
Future<List<String>?> editPaymentMethods(BuildContext context, List<String> current) {
  var picked = [...current];
  return showDialog<List<String>>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ways to pay'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('People choose one of these when they mark a payment.'),
            const SizedBox(height: 8),
            PaymentMethodsPicker(initial: current, onChanged: (v) => picked = v),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, picked), child: const Text('Save')),
      ],
    ),
  );
}
