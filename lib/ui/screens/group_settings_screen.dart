import 'package:flutter/material.dart';

import '../../data/repo.dart';
import '../../models/models.dart';
import '../widgets.dart';

/// Head user only: rename, who can change debts, payment approval and proof.
class GroupSettingsScreen extends StatefulWidget {
  final Group group;
  const GroupSettingsScreen({super.key, required this.group});

  @override
  State<GroupSettingsScreen> createState() => _GroupSettingsScreenState();
}

class _GroupSettingsScreenState extends State<GroupSettingsScreen> {
  late final _name = TextEditingController(text: widget.group.name);
  late DebtPolicy _policy = widget.group.debtPolicy;
  late bool _proof = widget.group.requireProof;
  late bool _approval = widget.group.paymentsNeedApproval;
  bool _saving = false;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) return showError(context, 'The group needs a name');
    setState(() => _saving = true);
    final ok = await attempt(
      context,
      () => repo.updateGroup(
        widget.group.id,
        name: _name.text,
        policy: _policy,
        requireProof: _proof,
        paymentsNeedApproval: _approval,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Group settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _name,
            style: t.textTheme.titleLarge,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Group name'),
          ),
          const SectionTitle('Who can change what people owe?'),
          _PolicyCard(
            selected: _policy == DebtPolicy.members,
            icon: Icons.groups_rounded,
            title: 'Everyone',
            body: 'Each person ticks the items they had and marks their own payments.',
            onTap: () => setState(() => _policy = DebtPolicy.members),
          ),
          _PolicyCard(
            selected: _policy == DebtPolicy.headOnly,
            icon: Icons.admin_panel_settings_rounded,
            title: 'Only me',
            body: 'Only you (and whoever set up a session) can choose who had what and record payments.',
            onTap: () => setState(() => _policy = DebtPolicy.headOnly),
          ),
          const SectionTitle('When someone pays, is it done?'),
          _PolicyCard(
            selected: _approval,
            icon: Icons.verified_user_rounded,
            title: 'I check it first',
            body: 'Payments wait until you confirm the money arrived. Only you can confirm.',
            onTap: () => setState(() => _approval = true),
          ),
          _PolicyCard(
            selected: !_approval,
            icon: Icons.bolt_rounded,
            title: 'Paid means done',
            body: 'A payment counts as soon as someone marks it paid. No checking needed.',
            onTap: () => setState(() => _approval = false),
          ),
          if (widget.group.paymentsNeedApproval && !_approval)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Text(
                'Payments already waiting for you will count as confirmed when you save.',
                style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
              ),
            ),
          const SectionTitle('Proof'),
          Card(
            child: SwitchListTile(
              value: _proof,
              onChanged: (v) => setState(() => _proof = v),
              title: const Text('Ask for proof of payment'),
              subtitle: const Text('People must add a photo or screenshot when they mark a payment.'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving…' : 'Save')),
          const SizedBox(height: 32),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: t.colorScheme.error),
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Delete "${widget.group.name}"?',
                message: 'All sessions and payments in this group will be deleted for everyone. This can\'t be undone.',
                action: 'Delete group',
              );
              if (!ok || !context.mounted) return;
              if (await attempt(context, () => repo.deleteGroup(widget.group.id)) && context.mounted) {
                Navigator.of(context).popUntil((r) => r.isFirst);
              }
            },
            icon: const Icon(Icons.delete_rounded),
            label: const Text('Delete group'),
          ),
        ],
      ),
    );
  }
}

class _PolicyCard extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title, body;
  final VoidCallback onTap;

  const _PolicyCard({
    required this.selected,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: Card(
        color: selected ? c.primaryContainer : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? c.primary : c.outlineVariant, width: selected ? 2.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, size: 36, color: c.primary),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(body),
                    ],
                  ),
                ),
                Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, color: c.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
