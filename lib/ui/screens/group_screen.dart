import 'dart:async';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/repo.dart';
import '../../logic/split_calculator.dart';
import '../../models/models.dart';
import '../debt_map.dart';
import '../payment_methods.dart';
import '../widgets.dart';
import 'bill_screen.dart';
import 'group_settings_screen.dart';

class GroupScreen extends StatefulWidget {
  final String groupId;
  const GroupScreen({super.key, required this.groupId});

  @override
  State<GroupScreen> createState() => _GroupScreenState();
}

class _GroupScreenState extends State<GroupScreen> {
  late final _group = repo.group(widget.groupId);
  late final _members = repo.memberIds(widget.groupId);
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Group?>(
      stream: _group,
      builder: (context, gSnap) {
        if (gSnap.connectionState == ConnectionState.active && gSnap.data == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyState(
              icon: Icons.group_off_rounded,
              title: 'Group not found',
              message: 'It may have been deleted, or you were removed.',
            ),
          );
        }
        final group = gSnap.data;
        if (group == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
        final isHead = group.headId == repo.me;

        return StreamBuilder<List<String>>(
          stream: _members,
          builder: (context, mSnap) {
            final memberIds = mSnap.data ?? const <String>[];
            return Scaffold(
              appBar: AppBar(
                title: Text(group.name),
                actions: [
                  if (isHead)
                    IconButton(
                      tooltip: 'Group settings',
                      iconSize: 30,
                      icon: const Icon(Icons.settings_rounded),
                      onPressed: () =>
                          Navigator.push(context, MaterialPageRoute(builder: (_) => GroupSettingsScreen(group: group))),
                    ),
                ],
              ),
              body: switch (_tab) {
                0 => _BillsTab(group: group),
                1 => _DebtsTab(group: group, memberIds: memberIds),
                _ => _PeopleTab(group: group, memberIds: memberIds),
              },
              floatingActionButton: _tab == 0
                  ? FloatingActionButton.extended(
                      onPressed: () => _newBill(context, group, memberIds),
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: const Text('New session'),
                    )
                  : null,
              bottomNavigationBar: NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: (i) => setState(() => _tab = i),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.receipt_long_rounded), label: 'Sessions'),
                  NavigationDestination(icon: Icon(Icons.hub_rounded), label: 'Who owes who'),
                  NavigationDestination(icon: Icon(Icons.people_rounded), label: 'People'),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _newBill(BuildContext context, Group group, List<String> memberIds) async {
    final result = await showDialog<({String title, String paidBy, List<String> methods})>(
      context: context,
      builder: (_) => _NewBillDialog(memberIds: memberIds),
    );
    if (result == null || !context.mounted) return;
    Bill? bill;
    final ok = await attempt(
      context,
      () async => bill = await repo.createBill(group.id, result.title, result.paidBy, paymentMethods: result.methods),
    );
    if (ok && context.mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => BillScreen(group: group, billId: bill!.id),
        ),
      );
    }
  }
}

class _NewBillDialog extends StatefulWidget {
  final List<String> memberIds;
  const _NewBillDialog({required this.memberIds});

  @override
  State<_NewBillDialog> createState() => _NewBillDialogState();
}

class _NewBillDialogState extends State<_NewBillDialog> {
  final _title = TextEditingController();
  late String _paidBy = repo.me;
  List<String> _methods = const ['Cash'];

  void _submit() {
    if (_title.text.trim().isEmpty) return;
    Navigator.pop(context, (title: _title.text.trim(), paidBy: _paidBy, methods: _methods));
  }

  @override
  Widget build(BuildContext context) {
    return ProfilesBuilder(
      builder: (context, profiles) => AlertDialog(
        title: const Text('New session'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _title,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                style: Theme.of(context).textTheme.titleLarge,
                decoration: const InputDecoration(labelText: 'What was it for?', hintText: 'e.g. Pizza night'),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              Text('Who paid?', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final id in widget.memberIds)
                    ChoiceChip(
                      avatar: Avatar(profiles.of(id), size: 28),
                      label: Text(id == repo.me ? 'Me' : profiles.of(id).displayName),
                      selected: _paidBy == id,
                      onSelected: (_) => setState(() => _paidBy = id),
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('How can people pay back?', style: Theme.of(context).textTheme.titleMedium),
              Text('They pick one of these when they mark a payment.', style: Theme.of(context).textTheme.bodyMedium),
              PaymentMethodsPicker(initial: _methods, onChanged: (v) => _methods = v),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: _submit, child: const Text('Start session')),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- bills tab

class _BillsTab extends StatefulWidget {
  final Group group;
  const _BillsTab({required this.group});

  @override
  State<_BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<_BillsTab> {
  late final _bills = repo.bills(widget.group.id);

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    return StreamBuilder<List<Bill>>(
      stream: _bills,
      builder: (context, snap) {
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final all = snap.data!;
        if (all.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_rounded,
            title: 'No sessions yet',
            message:
                'A session is one meal or outing. Tap "New session" to start one, then scan the receipt or type the items.',
          );
        }
        final open = all.where((b) => b.isOpen).toList();
        final closed = all.where((b) => !b.isOpen).toList();
        return ProfilesBuilder(
          builder: (context, profiles) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
            children: [
              if (open.isNotEmpty) const SectionTitle('Open'),
              for (final b in open) _BillTile(group: group, bill: b, payer: profiles.of(b.paidBy)),
              if (closed.isNotEmpty) const SectionTitle('Settled'),
              for (final b in closed) _BillTile(group: group, bill: b, payer: profiles.of(b.paidBy)),
            ],
          ),
        );
      },
    );
  }
}

class _BillTile extends StatelessWidget {
  final Group group;
  final Bill bill;
  final Profile payer;

  const _BillTile({required this.group, required this.bill, required this.payer});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final d = bill.createdAt.toLocal();
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: Avatar(payer),
        title: Text(bill.title, style: t.textTheme.titleLarge),
        subtitle: Text('${bill.paidBy == repo.me ? 'You' : payer.displayName} paid · ${d.day}/${d.month}/${d.year}'),
        trailing: bill.isOpen
            ? const Icon(Icons.chevron_right_rounded, size: 32)
            : Icon(Icons.check_circle_rounded, color: t.colorScheme.primary, size: 32, semanticLabel: 'Settled'),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BillScreen(group: group, billId: bill.id),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- debts tab

class _DebtsTab extends StatefulWidget {
  final Group group;
  final List<String> memberIds;

  const _DebtsTab({required this.group, required this.memberIds});

  @override
  State<_DebtsTab> createState() => _DebtsTabState();
}

class _DebtsTabState extends State<_DebtsTab> {
  StreamSubscription<List<Bill>>? _billChanges;
  Future<List<Debt>>? _debts;

  void _reload() => setState(() => _debts = repo.groupDebts(widget.group.id));

  @override
  void initState() {
    super.initState();
    // Recompute when any bill is added, closed or reopened. Item and payment
    // edits inside a bill are picked up on refresh.
    _billChanges = repo.bills(widget.group.id).listen((_) => _reload());
  }

  @override
  void didUpdateWidget(covariant _DebtsTab old) {
    super.didUpdateWidget(old);
    if (old.memberIds.length != widget.memberIds.length) _reload();
  }

  @override
  void dispose() {
    _billChanges?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        _reload();
        await _debts;
      },
      child: FutureBuilder<List<Debt>>(
        future: _debts,
        builder: (context, snap) {
          if (snap.hasError) {
            return ListView(
              children: const [
                EmptyState(icon: Icons.wifi_off_rounded, title: "Can't load", message: 'Pull down to try again.'),
              ],
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final debts = snap.data!;
          return ProfilesBuilder(
            builder: (context, profiles) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'From open sessions. Arrows point to the person who should get paid.',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 12),
                DebtMap(people: [for (final id in widget.memberIds) profiles.of(id)], debts: debts),
                const SectionTitle('In words'),
                if (debts.isEmpty)
                  const Text('Everyone is square. 🎉')
                else
                  for (final d in debts) _DebtRow(from: profiles.of(d.from), to: profiles.of(d.to), amount: d.amount),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DebtRow extends StatelessWidget {
  final Profile from, to;
  final double amount;

  const _DebtRow({required this.from, required this.to, required this.amount});

  String _name(Profile p) => p.id == repo.me ? 'You' : p.displayName;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Avatar(from, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: _name(from),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: from.id == repo.me ? ' owe ' : ' owes '),
                    TextSpan(
                      text: _name(to),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
                style: t.textTheme.titleMedium,
              ),
            ),
            Text(
              money(amount),
              style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: t.colorScheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- people tab

class _PeopleTab extends StatelessWidget {
  final Group group;
  final List<String> memberIds;

  const _PeopleTab({required this.group, required this.memberIds});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final isHead = group.headId == repo.me;
    return ProfilesBuilder(
      builder: (context, profiles) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: t.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Text('Invite code', style: t.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  SelectableText(
                    group.inviteCode,
                    style: t.textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 6),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Friends tap "Join with code" and type this.',
                    style: t.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => SharePlus.instance.share(
                      ShareParams(text: 'Join my group "${group.name}" on Hatily. Code: ${group.inviteCode}'),
                    ),
                    icon: const Icon(Icons.share_rounded),
                    label: const Text('Share code'),
                  ),
                ],
              ),
            ),
          ),
          SectionTitle('${memberIds.length} ${memberIds.length == 1 ? 'person' : 'people'}'),
          for (final id in memberIds)
            Card(
              child: ListTile(
                leading: Avatar(profiles.of(id)),
                title: Text(id == repo.me ? '${profiles.of(id).displayName} (you)' : profiles.of(id).displayName),
                subtitle: id == group.headId ? const Text('Runs the group') : null,
                trailing: _memberAction(context, id, isHead),
              ),
            ),
        ],
      ),
    );
  }

  Widget? _memberAction(BuildContext context, String id, bool isHead) {
    if (id == group.headId) return null;
    final self = id == repo.me;
    if (!isHead && !self) return null;
    return TextButton(
      onPressed: () async {
        final ok = await confirm(
          context,
          title: self ? 'Leave group?' : 'Remove person?',
          message: self
              ? 'You will stop seeing this group\'s sessions.'
              : 'They will stop seeing this group\'s sessions.',
          action: self ? 'Leave' : 'Remove',
        );
        if (!ok || !context.mounted) return;
        final done = await attempt(context, () => repo.removeMember(group.id, id));
        if (done && self && context.mounted) Navigator.pop(context);
      },
      child: Text(self ? 'Leave' : 'Remove'),
    );
  }
}
