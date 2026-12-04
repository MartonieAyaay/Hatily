import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../receipt/model_downloader.dart';
import '../../receipt/ocr_engine.dart' show OcrUnavailableException;
import '../../receipt/receipt_parser.dart';
import '../widgets.dart';
import 'model_download.dart';

class ScanResult {
  final List<({String name, double price})> items;
  final List<String> lines;
  const ScanResult(this.items, this.lines);
}

/// Reads a receipt photo on the device, then lets the person check and fix
/// the items before they are added to the bill.
class ScanReviewScreen extends StatefulWidget {
  final XFile image;
  const ScanReviewScreen({super.key, required this.image});

  @override
  State<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _Row {
  final TextEditingController name;
  final TextEditingController price;
  bool keep = true;

  _Row(String n, double p) : name = TextEditingController(text: n), price = TextEditingController(text: money(p));
}

class _ScanReviewScreenState extends State<ScanReviewScreen> {
  final _parser = ReceiptParser();
  ParsedReceipt? _receipt;
  List<_Row> _rows = [];
  String? _error;
  bool _busy = true;
  String _busyText = 'Reading your receipt…';

  @override
  void initState() {
    super.initState();
    _run(() => _parser.parseReceipt(widget.image));
  }

  @override
  void dispose() {
    _parser.dispose();
    super.dispose();
  }

  Future<void> _run(Future<ParsedReceipt?> Function() job, {String text = 'Reading your receipt…'}) async {
    setState(() {
      _busy = true;
      _busyText = text;
      _error = null;
    });
    try {
      final r = await job();
      if (!mounted) return;
      setState(() {
        if (r != null) {
          _receipt = r;
          _rows = [for (final i in r.items) _Row(i.item, i.price)];
        } else if (_receipt != null) {
          _error = "Couldn't tidy this receipt. The items below are unchanged.";
        }
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is OcrUnavailableException
            ? e.message
            : "Couldn't read this photo. Try a clearer photo, or add items by hand.";
        _busy = false;
      });
    }
  }

  Future<void> _clean() async {
    if (!await ModelDownloader.isDownloaded()) {
      if (!mounted) return;
      final ok = await confirm(
        context,
        title: 'Download the helper?',
        message: 'Tidying item names needs a one-time download of about 940 MB. It then works offline.',
        action: 'Download',
      );
      if (!ok || !mounted || !await showModelDownload(context)) return;
    }
    final lines = _receipt!.lines;
    await _run(() => _parser.cleanItemNames(lines), text: 'Tidying item names… this can take a little while');
  }

  double get _sum => _rows.where((r) => r.keep).fold(0.0, (a, r) => a + (parseMoneyInput(r.price.text) ?? 0));

  void _done() {
    final items = <({String name, double price})>[];
    for (final r in _rows.where((r) => r.keep)) {
      final p = parseMoneyInput(r.price.text);
      if (r.name.text.trim().isEmpty || p == null) {
        showError(context, 'Each item needs a name and a price, or untick it.');
        return;
      }
      items.add((name: r.name.text.trim(), price: p));
    }
    if (items.isEmpty) {
      showError(context, 'There are no items to add.');
      return;
    }
    Navigator.pop(context, ScanResult(items, _receipt?.lines ?? const []));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final r = _receipt;

    Widget body;
    if (_busy) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(_busyText, style: t.textTheme.titleMedium),
          ],
        ),
      );
    } else if (r == null) {
      body = EmptyState(icon: Icons.error_outline_rounded, title: "Couldn't read it", message: _error ?? '');
    } else {
      final matches = (_sum - r.total).abs() <= 0.01;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (_error != null)
            Card(
              color: t.colorScheme.errorContainer,
              child: ListTile(title: Text(_error!)),
            ),
          Card(
            color: matches ? t.colorScheme.primaryContainer : t.colorScheme.tertiaryContainer,
            child: ListTile(
              leading: Icon(matches ? Icons.check_circle_rounded : Icons.warning_amber_rounded, size: 32),
              title: Text(matches ? 'Items add up to the total' : "Items don't add up to the total"),
              subtitle: Text(
                'Items: ${money(_sum)}   ·   Receipt total: ${money(r.total)}\n'
                '${matches ? 'Still, give it a quick look.' : 'Please check the prices below.'}',
              ),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  r.source == ParseSource.localLlm ? 'Tidied on this device' : 'Read on this device',
                  style: t.textTheme.bodyMedium,
                ),
              ),
              if (!kIsWeb)
                TextButton.icon(
                  onPressed: r.lines.isEmpty ? null : _clean,
                  icon: const Icon(Icons.auto_fix_high_rounded),
                  label: const Text('Clean item names'),
                ),
            ],
          ),
          const SectionTitle('Items'),
          if (_rows.isEmpty) Text('No items found. Add them below.', style: t.textTheme.bodyLarge),
          for (final row in _rows)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
                child: Row(
                  children: [
                    Checkbox(
                      value: row.keep,
                      onChanged: (v) => setState(() => row.keep = v ?? true),
                      semanticLabel: 'Include ${row.name.text}',
                    ),
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: row.name,
                        enabled: row.keep,
                        decoration: const InputDecoration(labelText: 'Item', isDense: true),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: row.price,
                        enabled: row.keep,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Price', isDense: true),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          TextButton.icon(
            onPressed: () => setState(() => _rows.add(_Row('', 0))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a missing item'),
          ),
          const SectionTitle('What the receipt says'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                r.lines.isEmpty ? '(no text found)' : r.lines.join('\n'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 15, height: 1.4),
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Check the receipt')),
      body: body,
      bottomNavigationBar: r == null || _busy
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _done,
                  child: Text('Add ${_rows.where((x) => x.keep).length} items to the session'),
                ),
              ),
            ),
    );
  }
}
