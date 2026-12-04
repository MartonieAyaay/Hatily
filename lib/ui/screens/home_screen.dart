import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/repo.dart';
import '../../logic/split_calculator.dart';
import '../../models/models.dart';
import '../../receipt/model_downloader.dart';
import '../install_card.dart';
import '../theme.dart';
import '../widgets.dart';
import 'group_screen.dart';
import 'model_download.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// What you owe and are owed, overall and per group, in cents.
class _Balances {
  final int youOwe, owedToYou;

  /// Positive when people in that group owe you.
  final Map<String, int> netByGroup;

  const _Balances(this.youOwe, this.owedToYou, this.netByGroup);
}

class _HomeScreenState extends State<HomeScreen> {
  final _groups = repo.myGroups();
  Future<_Balances>? _balances;
  String _balancesKey = '';

  Future<_Balances> _loadBalances(List<Group> groups) async {
    var owe = 0, owed = 0;
    final byGroup = <String, int>{};
    final all = await Future.wait([for (final g in groups) repo.groupDebts(g.id)]);
    for (var i = 0; i < groups.length; i++) {
      var net = 0;
      for (final d in netDebts(all[i])) {
        if (d.from == repo.me) net -= d.cents;
        if (d.to == repo.me) net += d.cents;
      }
      byGroup[groups[i].id] = net;
      if (net < 0) owe -= net;
      if (net > 0) owed += net;
    }
    return _Balances(owe, owed, byGroup);
  }

  /// Recomputed when the group list changes or you come back from a group.
  Future<_Balances> _balancesFor(List<Group> groups) {
    final key = groups.map((g) => g.id).join(',');
    if (_balances == null || key != _balancesKey) {
      _balancesKey = key;
      _balances = _loadBalances(groups);
    }
    return _balances!;
  }

  Future<void> _open(BuildContext context, String groupId) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupScreen(groupId: groupId)));
    if (mounted) setState(() => _balances = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<List<Group>>(
          stream: _groups,
          builder: (context, snap) {
            if (snap.hasError) {
              return const EmptyState(
                icon: Icons.wifi_off_rounded,
                title: "Can't load groups",
                message: 'Check your internet connection.',
              );
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final groups = snap.data!;
            return FutureBuilder<_Balances>(
              future: _balancesFor(groups),
              builder: (context, b) => RefreshIndicator(
                onRefresh: () {
                  setState(() => _balances = null);
                  return _balancesFor(groups);
                },
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    const _Header(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: _BalanceCard(balances: b.data, failed: b.hasError, onJoin: () => _joinGroup(context)),
                    ),
                    _QuickActions(onNewGroup: () => _createGroup(context), onJoin: () => _joinGroup(context)),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Column(children: [InstallCard(), ModelOfferCard()]),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: groups.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.only(top: 32),
                              child: EmptyState(
                                icon: Icons.groups_rounded,
                                title: 'No groups yet',
                                message:
                                    'Make a group for the people you eat or travel with, '
                                    'or join one with a code from a friend.',
                              ),
                            )
                          : _GroupList(
                              groups: groups,
                              netByGroup: b.data?.netByGroup,
                              onOpen: (g) => _open(context, g.id),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _createGroup(BuildContext context) async {
    final name = await _ask(
      context,
      title: 'Name your group',
      label: 'Group name',
      hint: 'e.g. Family dinners',
      action: 'Make group',
    );
    if (name == null || !context.mounted) return;
    Group? g;
    final ok = await attempt(context, () async => g = await repo.createGroup(name));
    if (ok && context.mounted) await _open(context, g!.id);
  }

  Future<void> _joinGroup(BuildContext context) async {
    final code = await _ask(
      context,
      title: 'Join a group',
      label: 'Invite code',
      hint: '6 letters or numbers',
      action: 'Join',
      caps: true,
    );
    if (code == null || !context.mounted) return;
    String? id;
    final ok = await attempt(context, () async => id = await repo.joinGroup(code));
    if (ok && context.mounted) await _open(context, id!);
  }
}

/// "Hi, Maria!" next to your avatar.
class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ProfilesBuilder(
      builder: (context, profiles) {
        final me = profiles.of(repo.me);
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 4, 0),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Your profile',
                iconSize: 44,
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
                icon: Avatar(me, size: 44),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Hi, '),
                          TextSpan(
                            text: '${me.displayName}!',
                            style: TextStyle(color: t.colorScheme.primary, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                      style: t.textTheme.titleMedium?.copyWith(
                        color: t.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Hatily · split bills with friends',
                      style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (!kIsWeb)
                PopupMenuButton<String>(
                  tooltip: 'More',
                  onSelected: (v) async {
                    if (v == 'model') {
                      if (await ModelDownloader.isDownloaded()) {
                        if (context.mounted) await deleteModel(context);
                      } else if (context.mounted) {
                        await showModelDownload(context);
                      }
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'model', child: Text('Receipt helper (download or remove)')),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Green gradient card: what you owe and what you're owed, across groups.
class _BalanceCard extends StatelessWidget {
  final _Balances? balances;
  final bool failed;
  final VoidCallback onJoin;

  const _BalanceCard({required this.balances, required this.failed, required this.onJoin});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final h = HatilyColors.of(context);
    final b = balances;
    final net = b == null ? null : b.owedToYou - b.youOwe;
    final on = h.onCard;
    final soft = on.withValues(alpha: 0.9);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(color: Color(0x24000000), offset: Offset(0, 2.4), blurRadius: 7.2),
          BoxShadow(color: Color(0x14000000), blurRadius: 2.4),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: h.cardGradient),
          child: Stack(
            children: [
              // Soft circles in the bottom-right corner.
              for (final (right, bottom, alpha) in const [
                (-18.0, -24.0, 0.18),
                (45.0, -36.0, 0.14),
                (-16.0, 13.0, 0.1),
              ])
                Positioned(
                  right: right,
                  bottom: bottom,
                  child: Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withValues(alpha: alpha),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      net == null || net >= 0 ? 'Friends owe you' : 'You owe friends',
                      style: t.textTheme.bodyLarge?.copyWith(color: soft),
                    ),
                    const SizedBox(height: 4),
                    if (net != null)
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '₱ ',
                              style: t.textTheme.titleMedium?.copyWith(color: on),
                            ),
                            TextSpan(text: money(fromCents(net.abs()))),
                          ],
                        ),
                        style: t.textTheme.displaySmall?.copyWith(color: on, fontWeight: FontWeight.w700),
                      )
                    else if (failed)
                      Text("Couldn't add up your balance", style: t.textTheme.titleMedium?.copyWith(color: on))
                    else
                      SizedBox(
                        height: 48,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox.square(
                            dimension: 24,
                            child: CircularProgressIndicator(strokeWidth: 3, color: on),
                          ),
                        ),
                      ),
                    if (b != null)
                      Text(
                        'You owe ₱${money(fromCents(b.youOwe))}  ·  Owed to you ₱${money(fromCents(b.owedToYou))}',
                        style: t.textTheme.bodyMedium?.copyWith(color: soft),
                      ),
                    const SizedBox(height: 12),
                    // Light pill on the card.
                    Material(
                      color: t.colorScheme.primaryContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: t.colorScheme.primary, width: 1.2),
                      ),
                      child: InkWell(
                        onTap: onJoin,
                        customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.qr_code_rounded, size: 20, color: t.colorScheme.primary),
                                const SizedBox(width: 6),
                                Text(
                                  'Join with code',
                                  style: t.textTheme.titleSmall?.copyWith(
                                    color: t.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Row of round shortcut buttons on a white strip.
class _QuickActions extends StatelessWidget {
  final VoidCallback onNewGroup, onJoin;
  const _QuickActions({required this.onNewGroup, required this.onJoin});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget action(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: t.colorScheme.primaryContainer,
                child: Icon(icon, color: t.colorScheme.primary, size: 28),
              ),
              const SizedBox(height: 10),
              Text(label, textAlign: TextAlign.center, style: t.textTheme.bodyLarge),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(color: t.cardTheme.color, boxShadow: HatilyColors.of(context).shadow),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          action(Icons.group_add_rounded, 'New group', onNewGroup),
          action(Icons.login_rounded, 'Join group', onJoin),
          action(
            Icons.face_rounded,
            'My profile',
            () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen())),
          ),
        ],
      ),
    );
  }
}

/// White card listing your groups with your balance in each.
class _GroupList extends StatelessWidget {
  final List<Group> groups;
  final Map<String, int>? netByGroup;
  final ValueChanged<Group> onOpen;

  const _GroupList({required this.groups, required this.netByGroup, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(top: 8),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('Your groups', style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
          ),
          for (var i = 0; i < groups.length; i++) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            _GroupRow(group: groups[i], net: netByGroup?[groups[i].id], onTap: () => onOpen(groups[i])),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _GroupRow extends StatelessWidget {
  final Group group;

  /// Your balance in cents; null while loading.
  final int? net;
  final VoidCallback onTap;

  const _GroupRow({required this.group, required this.net, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final h = HatilyColors.of(context);
    final n = net;
    final (color, soft, note) = switch (n) {
      null => (t.colorScheme.primary, t.colorScheme.primaryContainer, ''),
      > 0 => (h.positive, h.positiveSoft, '+₱${money(fromCents(n))}'),
      < 0 => (h.negative, h.negativeSoft, '-₱${money(fromCents(-n))}'),
      _ => (t.colorScheme.onSurfaceVariant, t.colorScheme.primaryContainer, 'Settled'),
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: soft,
              child: Text(
                group.name.characters.first.toUpperCase(),
                style: t.textTheme.titleMedium?.copyWith(
                  color: n != null && n < 0 ? h.negative : t.colorScheme.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(group.name, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    group.headId == repo.me ? 'You run this group' : 'Member',
                    style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Text(
              note,
              style: t.textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.w700),
            ),
            Icon(Icons.chevron_right_rounded, color: t.colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }
}

/// A one-field dialog. Returns the trimmed text or null if cancelled.
Future<String?> _ask(
  BuildContext context, {
  required String title,
  required String label,
  String? hint,
  required String action,
  bool caps = false,
}) {
  final c = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      void submit() {
        if (c.text.trim().isNotEmpty) Navigator.pop(ctx, c.text.trim());
      }

      return AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.sentences,
          style: Theme.of(ctx).textTheme.titleLarge,
          decoration: InputDecoration(labelText: label, hintText: hint),
          onSubmitted: (_) => submit(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: submit, child: Text(action)),
        ],
      );
    },
  );
}
