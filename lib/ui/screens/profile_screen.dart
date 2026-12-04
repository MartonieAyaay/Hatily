import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/repo.dart';
import '../../models/models.dart';
import '../widgets.dart';
import 'home_screen.dart';

const _emojis = ['🙂', '😎', '🤠', '🥳', '😺', '🐶', '🦊', '🐼', '🐸', '🦁', '🐵', '🐧', '🌻', '🍕', '⚽', '🎸'];
const _colors = [0xFF4CAF50, 0xFF00897B, 0xFF1E88E5, 0xFF8E24AA, 0xFFF4511E, 0xFFFFB300, 0xFF6D4C41, 0xFF546E7A];

/// Edit your name and avatar. On first launch it is the welcome screen.
class ProfileScreen extends StatefulWidget {
  final bool firstTime;
  const ProfileScreen({super.key, this.firstTime = false});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController();
  String _emoji = _emojis.first;
  int _color = _colors.first;
  String? _photoPath;
  XFile? _newPhoto;
  bool _removePhoto = false;
  bool _saving = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    repo.myProfile().then((p) {
      if (!mounted) return;
      setState(() {
        if (!widget.firstTime) _name.text = p.displayName;
        _emoji = p.avatarEmoji;
        _color = p.avatarColor.toARGB32();
        _photoPath = p.avatarPath;
        _loaded = true;
      });
    });
  }

  Future<void> _pickPhoto() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, imageQuality: 85);
    if (x == null) return;
    setState(() {
      _newPhoto = x;
      _removePhoto = false;
    });
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      showError(context, 'Please type your name');
      return;
    }
    setState(() => _saving = true);
    final ok = await attempt(
      context,
      () => repo.updateProfile(
        name: _name.text,
        emoji: _emoji,
        color: _color,
        photo: _newPhoto,
        removePhoto: _removePhoto,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) return;
    if (widget.firstTime) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));
    } else {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final preview = Profile(
      id: '',
      displayName: _name.text,
      avatarEmoji: _emoji,
      avatarColor: Color(_color),
      avatarPath: _removePhoto ? null : _photoPath,
    );
    final hasPhoto = _newPhoto != null || (!_removePhoto && _photoPath != null);

    return Scaffold(
      appBar: AppBar(title: Text(widget.firstTime ? 'Welcome to Hatily' : 'Your profile')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.firstTime)
                  Text(
                    'Split the bill with friends and family. First, tell your group who you are.',
                    style: t.textTheme.bodyLarge,
                  ),
                const SizedBox(height: 24),
                Center(
                  child: _newPhoto != null
                      ? ClipOval(child: XFileImage(_newPhoto!, width: 120, height: 120))
                      : Avatar(preview, size: 120),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: _pickPhoto,
                      icon: const Icon(Icons.photo_rounded),
                      label: Text(hasPhoto ? 'Change photo' : 'Use a photo'),
                    ),
                    if (hasPhoto)
                      TextButton(
                        onPressed: () => setState(() {
                          _newPhoto = null;
                          _removePhoto = true;
                        }),
                        child: const Text('Remove photo'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _name,
                  autofocus: widget.firstTime,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 40,
                  style: t.textTheme.titleLarge,
                  decoration: const InputDecoration(labelText: 'Your name'),
                  onChanged: (_) => setState(() {}),
                ),
                if (!hasPhoto) ...[
                  const SectionTitle('Pick a face'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final e in _emojis)
                        _Choice(
                          selected: e == _emoji,
                          label: 'Avatar $e',
                          onTap: () => setState(() => _emoji = e),
                          child: Text(e, style: const TextStyle(fontSize: 28)),
                        ),
                    ],
                  ),
                  const SectionTitle('Pick a color'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in _colors)
                        _Choice(
                          selected: c == _color,
                          label: 'Color',
                          onTap: () => setState(() => _color = c),
                          child: CircleAvatar(backgroundColor: Color(c), radius: 18),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 32),
                FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : (widget.firstTime ? 'Start' : 'Save')),
                ),
              ],
            ),
    );
  }
}

class _Choice extends StatelessWidget {
  final bool selected;
  final String label;
  final VoidCallback onTap;
  final Widget child;

  const _Choice({required this.selected, required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: selected ? c.primaryContainer : null,
            border: Border.all(color: selected ? c.primary : c.outlineVariant, width: selected ? 3 : 1),
          ),
          child: child,
        ),
      ),
    );
  }
}
