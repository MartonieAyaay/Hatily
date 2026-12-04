import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';

import '../data/repo.dart';
import '../models/models.dart';

String money(double v) => v.toStringAsFixed(2);

/// Reads a typed amount: "12.50", "12,50", "1,234.50" or "₱ 12".
double? parseMoneyInput(String s) {
  var t = s.trim().replaceAll(RegExp(r'[^\d.,-]'), '');
  if (!t.contains('.') && RegExp(r',\d{1,2}$').hasMatch(t)) t = t.replaceFirst(',', '.');
  return double.tryParse(t.replaceAll(',', ''));
}

/// Shows a picked photo on any platform (web has no file system).
class XFileImage extends StatelessWidget {
  final XFile file;
  final double? width, height;

  const XFileImage(this.file, {super.key, this.width, this.height});

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: file.readAsBytes(),
    builder: (context, snap) => snap.hasData
        ? Image.memory(snap.data!, width: width, height: height, fit: BoxFit.cover)
        : SizedBox(width: width, height: height),
  );
}

class Avatar extends StatelessWidget {
  final Profile profile;
  final double size;
  final bool ring;

  const Avatar(this.profile, {super.key, this.size = 44, this.ring = false});

  @override
  Widget build(BuildContext context) {
    final photo = profile.avatarPath;
    final child = photo != null
        ? ClipOval(
            child: Image.network(
              repo.avatarUrl(photo),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _emoji(),
            ),
          )
        : _emoji();
    return Semantics(
      label: profile.displayName,
      image: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: ring ? Border.all(color: Theme.of(context).colorScheme.primary, width: 3) : null,
        ),
        child: child,
      ),
    );
  }

  Widget _emoji() => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: profile.avatarColor, shape: BoxShape.circle),
    child: Text(profile.avatarEmoji, style: TextStyle(fontSize: size * 0.5)),
  );
}

/// Shows an error in a snackbar in plain words.
void showError(BuildContext context, Object error) {
  var msg = error.toString();
  if (error is Exception) msg = msg.replaceFirst(RegExp(r'^\w*Exception:?\s*'), '');
  final m = RegExp(r'message: ([^,]+)').firstMatch(msg);
  if (m != null) msg = m.group(1)!;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
}

/// Runs [action], showing any error, and returns whether it succeeded.
Future<bool> attempt(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const EmptyState({super.key, required this.icon, required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: t.colorScheme.primary),
            const SizedBox(height: 16),
            Text(title, style: t.textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              message,
              style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String text;
  const SectionTitle(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
  );
}

/// Asks a yes/no question with the action named on the button.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

/// Rebuilds with the latest profiles map so names and avatars stay live.
class ProfilesBuilder extends StatelessWidget {
  final Widget Function(BuildContext, Map<String, Profile>) builder;
  const ProfilesBuilder({super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Map<String, Profile>>(
    valueListenable: repo.profiles,
    builder: (context, profiles, _) => builder(context, profiles),
  );
}

extension ProfileLookup on Map<String, Profile> {
  Profile of(String id) => this[id] ?? Profile.unknown(id);
}
