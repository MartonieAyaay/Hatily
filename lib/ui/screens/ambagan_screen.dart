import 'package:flutter/material.dart';

import '../../data/repo.dart';
import '../../logic/split_calculator.dart';
import '../../models/models.dart';
import '../widgets.dart';

/// For the session maker (and group head): choose who chips in for every
/// item on one page. Changes save as you tap.
class AmbaganScreen extends StatefulWidget {
  final String billId;
  final List<String> people;

  const AmbaganScreen({super.key, required this.billId, required this.people});

  @override
  State<AmbaganScreen> createState() => _AmbaganScreenState();
}

class _AmbaganScreenState extends State<AmbaganScreen> {
  late final _items = repo.items(widget.billId);
  late final _shares = repo.shares(widget.billId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BillItem>>(
      stream: _items,
      builder: (context, i) => StreamBuilder<List<ItemShare>>(
        stream: _shares,
        builder: (context, s) {
          if (!i.hasData || !s.hasData) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return ProfilesBuilder(builder: (context, profiles) => _build(context, i.data!, s.data!, profiles));
        },
      ),
    );
  }

  Widget _build(BuildContext context, List<BillItem> items, List<ItemShare> shares, Map<String, Profile> profiles) {
    final t = Theme.of(context);
    final people = widget.people;
    final on = <String, Set<String>>{for (final it in items) it.id: {}};
    for (final sh in shares) {
      on[sh.itemId]?.add(sh.userId);
    }
    final itemIds = [for (final it in items) it.id];
    bool onEverything(String uid) => items.isNotEmpty && items.every((it) => on[it.id]!.contains(uid));
    String name(String uid) => uid == repo.me ? 'Me' : profiles.of(uid).displayName;

    return Scaffold(
      appBar: AppBar(title: const Text("Who's in the ambagan?")),
      body: items.isEmpty
          ? const EmptyState(
              icon: Icons.receipt_long_rounded,
              title: 'No items yet',
              message: 'Add items or scan the receipt first.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                Text('Tick who chips in for each item. Changes save right away.', style: t.textTheme.bodyLarge),

                // ------------------------------------------ whole session
                const SectionTitle('Add someone to every item'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final uid in people)
                      FilterChip(
                        avatar: Avatar(profiles.of(uid), size: 28),
                        label: Text(name(uid)),
                        selected: onEverything(uid),
                        materialTapTargetSize: MaterialTapTargetSize.padded,
                        tooltip: onEverything(uid) ? 'Remove from every item' : 'Add to every item',
                        onSelected: (v) =>
                            attempt(context, () => repo.setPersonOnItems(widget.billId, uid, itemIds, v)),
                      ),
                  ],
                ),

                // ------------------------------------------ per item
                SectionTitle('Items (${items.length})'),
                for (final it in items) _itemCard(context, it, on[it.id]!, profiles, name),
                const SizedBox(height: 12),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
              ],
            ),
    );
  }

  Widget _itemCard(
    BuildContext context,
    BillItem item,
    Set<String> sharers,
    Map<String, Profile> profiles,
    String Function(String) name,
  ) {
    final t = Theme.of(context);
    final people = widget.people;
    final allOn = people.every(sharers.contains);
    final each = sharers.isEmpty ? null : itemShares(toCents(item.price), sharers.toList());
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.name, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                ),
                Text(money(item.price), style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            Text(
              each == null
                  ? 'Nobody yet'
                  : sharers.length == 1
                  ? '${name(sharers.first)} pays all of it'
                  : '${sharers.length} people · about ${money(fromCents(each.values.first))} each',
              style: t.textTheme.bodyMedium?.copyWith(color: each == null ? t.colorScheme.error : null),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final uid in people)
                  FilterChip(
                    avatar: Avatar(profiles.of(uid), size: 28),
                    label: Text(name(uid)),
                    selected: sharers.contains(uid),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: (v) => attempt(context, () => repo.setShare(widget.billId, item.id, uid, v)),
                  ),
                if (people.length > 2)
                  ActionChip(
                    avatar: Icon(allOn ? Icons.remove_done_rounded : Icons.done_all_rounded),
                    label: Text(allOn ? 'Nobody' : 'Everyone'),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onPressed: () => attempt(
                      context,
                      () => repo.setPeopleOnItem(
                        widget.billId,
                        item.id,
                        allOn
                            ? people
                            : [
                                for (final uid in people)
                                  if (!sharers.contains(uid)) uid,
                              ],
                        !allOn,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
