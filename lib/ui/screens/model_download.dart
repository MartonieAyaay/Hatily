import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/prefs.dart';
import '../../receipt/model_downloader.dart';
import '../widgets.dart';

const skippedModelKey = 'model_download_skipped';

/// Offers the optional ~940 MB receipt model. Shown on the home screen until
/// it's downloaded or the person taps "Not now". Scanning works without it.
class ModelOfferCard extends StatefulWidget {
  const ModelOfferCard({super.key});

  @override
  State<ModelOfferCard> createState() => _ModelOfferCardState();
}

class _ModelOfferCardState extends State<ModelOfferCard> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) return; // the local model can't run in a browser
    () async {
      final show = !await ModelDownloader.isDownloaded() && !await Prefs.getBool(skippedModelKey);
      if (mounted) setState(() => _visible = show);
    }();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final t = Theme.of(context);
    return Card(
      color: t.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: t.colorScheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(child: Text('Smarter receipt reading', style: t.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Download a helper (about 940 MB) that tidies up hard-to-read receipts. It runs on this '
              'device, works offline and is free. Wi-Fi recommended. You can scan receipts without it.',
              style: t.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () async {
                    final ok = await showModelDownload(context);
                    if (ok && mounted) setState(() => _visible = false);
                  },
                  child: const Text('Download'),
                ),
                TextButton(
                  onPressed: () {
                    Prefs.setBool(skippedModelKey, true);
                    setState(() => _visible = false);
                  },
                  child: const Text('Not now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the download with a progress bar. Returns true once the model is ready.
Future<bool> showModelDownload(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DownloadDialog(),
  );
  return ok ?? false;
}

class _DownloadDialog extends StatefulWidget {
  const _DownloadDialog();

  @override
  State<_DownloadDialog> createState() => _DownloadDialogState();
}

class _DownloadDialogState extends State<_DownloadDialog> {
  StreamSubscription<double>? _sub;
  double _progress = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    setState(() => _error = null);
    _sub = ModelDownloader.download().listen(
      (p) => setState(() => _progress = p),
      onError: (Object e) => setState(() => _error = 'Download stopped. Check your connection and try again.'),
      onDone: () {
        if (_error == null && mounted) Navigator.pop(context, true);
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mb = (_progress * ModelDownloader.expectedBytes / 1e6).round();
    final totalMb = (ModelDownloader.expectedBytes / 1e6).round();
    return AlertDialog(
      title: const Text('Downloading helper'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LinearProgressIndicator(value: _progress, minHeight: 12, borderRadius: BorderRadius.circular(6)),
          const SizedBox(height: 12),
          Text(_error ?? '${(_progress * 100).toStringAsFixed(0)}%  ·  $mb of $totalMb MB'),
          const SizedBox(height: 8),
          if (_error == null) const Text('You can keep this open or pause and continue later.'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            _sub?.cancel();
            Navigator.pop(context, false);
          },
          child: const Text('Pause'),
        ),
        if (_error != null) FilledButton(onPressed: _start, child: const Text('Try again')),
      ],
    );
  }
}

/// Small helper for screens that want to report model state.
Future<void> deleteModel(BuildContext context) async {
  if (await confirm(
    context,
    title: 'Remove helper?',
    message: 'Frees about 940 MB. Receipt scanning still works.',
    action: 'Remove',
  )) {
    await ModelDownloader.delete();
  }
}
