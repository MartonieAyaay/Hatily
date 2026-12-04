import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/install_prompt.dart' as pwa;
import '../platform/install_prompt.dart' show InstallState;

/// Suggests installing the website as an app. Hidden once installed, when
/// dismissed, or outside the browser.
class InstallCard extends StatefulWidget {
  const InstallCard({super.key});

  @override
  State<InstallCard> createState() => _InstallCardState();
}

class _InstallCardState extends State<InstallCard> {
  InstallState _state = InstallState.none;
  bool _dismissed = true;
  final _timers = <Timer>[];

  @override
  void initState() {
    super.initState();
    _check();
    // Browsers decide a page is installable a few seconds after it loads.
    for (final s in [2, 6, 15]) {
      _timers.add(Timer(Duration(seconds: s), _check));
    }
  }

  void _check() {
    if (!mounted) return;
    setState(() {
      _state = pwa.installState();
      _dismissed = pwa.installDismissed();
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  void _notNow() {
    pwa.dismissInstall();
    setState(() => _dismissed = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed || (_state != InstallState.prompt && _state != InstallState.ios)) {
      return const SizedBox.shrink();
    }
    final t = Theme.of(context);
    final ios = _state == InstallState.ios;
    return Card(
      color: t.colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.install_mobile_rounded, color: t.colorScheme.onSecondaryContainer),
                const SizedBox(width: 8),
                Expanded(child: Text('Put Hatily on your home screen', style: t.textTheme.titleMedium)),
              ],
            ),
            const SizedBox(height: 8),
            if (ios)
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'In Safari, tap '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(Icons.ios_share_rounded, size: 20, semanticLabel: 'Share'),
                    ),
                    const TextSpan(text: ' Share, then '),
                    const TextSpan(
                      text: 'Add to Home Screen',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const TextSpan(text: '. It opens like a normal app.'),
                  ],
                ),
                style: t.textTheme.bodyLarge,
              )
            else
              Text(
                'Open it like a normal app, with its own icon. It\'s free and takes a second.',
                style: t.textTheme.bodyLarge,
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!ios)
                  FilledButton.icon(
                    onPressed: () async {
                      await pwa.install();
                      _check();
                    },
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Install Hatily'),
                  ),
                TextButton(onPressed: _notNow, child: Text(ios ? 'Got it' : 'Not now')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
