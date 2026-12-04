import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../data/repo.dart';
import '../../logic/split_calculator.dart';
import '../../models/models.dart';
import '../payment_methods.dart';
import '../session_overview.dart';
import '../theme.dart';
import '../widgets.dart';
import 'ambagan_screen.dart';
import 'scan_review_screen.dart';

/// Picks a photo: camera or gallery on phones, a file on desktop.
Future<XFile?> pickPhoto(BuildContext context, {String title = 'Add a photo'}) async {
  ImageSource? source = ImageSource.gallery;
  if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
    source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded, size: 32),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded, size: 32),
              title: const Text('Choose from photos'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
  if (source == null) return null;
  final x = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 90);
  return x;
}

class BillScreen extends StatefulWidget {
  final Group group;
  final String billId;

  const BillScreen({super.key, required this.group, required this.billId});

  @override
  State<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends State<BillScreen> {
  late final _bill = repo.bill(widget.billId);
  late final _items = repo.items(widget.billId);
  late final _shares = repo.shares(widget.billId);
  late final _payments = repo.payments(widget.billId);
  late final _members = repo.memberIds(widget.group.id);
  late final _attachments = repo.attachments(widget.billId);

  Group get group => widget.group;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Bill?>(
      stream: _bill,
      builder: (context, b) => StreamBuilder<List<BillItem>>(
        stream: _items,
        builder: (context, i) => StreamBuilder<List<ItemShare>>(
          stream: _shares,
          builder: (context, s) => StreamBuilder<List<Payment>>(
            stream: _payments,
            builder: (context, p) => StreamBuilder<List<String>>(
              stream: _members,
              builder: (context, m) => StreamBuilder<List<ItemAttachment>>(
                // Optional: if this fails (e.g. table not migrated yet) the
                // session still works, just without item receipts.
                stream: _attachments,
                builder: (context, a) {
                  if (b.connectionState == ConnectionState.active && b.data == null) {
                    return Scaffold(
                      appBar: AppBar(),
                      body: const EmptyState(
                        icon: Icons.receipt_long_rounded,
                        title: 'Session not found',
                        message: 'It may have been deleted.',
                      ),
                    );
                  }
                  if (b.data == null || !i.hasData || !s.hasData || !p.hasData || !m.hasData) {
                    return const Scaffold(body: Center(child: CircularProgressIndicator()));
                  }
                  return ProfilesBuilder(
                    builder: (context, profiles) =>
                        _build(context, b.data!, i.data!, s.data!, p.data!, m.data!, a.data ?? const [], profiles),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _build(
    BuildContext context,
    Bill bill,
    List<BillItem> items,
    List<ItemShare> shares,
    List<Payment> payments,
    List<String> memberIds,
    List<ItemAttachment> attachments,
    Map<String, Profile> profiles,
  ) {
    final t = Theme.of(context);
    final me = repo.me;
    final isCreator = bill.createdBy == me;
    final isHead = group.headId == me;
    final canEditItems = bill.isOpen && isCreator;
    bool canEditDebtOf(String userId) =>
        bill.isOpen && (isHead || isCreator || (group.debtPolicy == DebtPolicy.members && userId == me));

    final sharersOf = <String, List<String>>{};
    for (final s in shares) {
      (sharersOf[s.itemId] ??= []).add(s.userId);
    }
    final paidConfirmed = <String, int>{};
    final paidPending = <String, int>{};
    for (final pay in payments.where((x) => x.toUser == bill.paidBy)) {
      final map = pay.confirmed ? paidConfirmed : paidPending;
      map[pay.fromUser] = (map[pay.fromUser] ?? 0) + toCents(pay.amount);
    }
    final split = splitBill(
      items: {for (final it in items) it.id: toCents(it.price)},
      sharers: sharersOf,
      paidBy: bill.paidBy,
      paid: paidConfirmed,
    );
    final payer = profiles.of(bill.paidBy);
    // People in the group plus anyone on the bill who has since left.
    final people = {...memberIds, ...split.shareOf.keys}.toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(bill.title),
        actions: [
          if (isCreator || isHead)
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (v) async {
                if (v == 'rename') _rename(context, bill);
                if (v == 'methods') _editMethods(context, bill);
                if (v == 'delete') _delete(context, bill);
              },
              itemBuilder: (_) => [
                if (isCreator) const PopupMenuItem(value: 'rename', child: Text('Rename session')),
                if (isCreator && bill.isOpen) const PopupMenuItem(value: 'methods', child: Text('Ways to pay')),
                const PopupMenuItem(value: 'delete', child: Text('Delete session')),
              ],
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          // ---------------------------------------------------- overview
          const SizedBox(height: 4),
          SessionOverview(
            split: split,
            paidBy: bill.paidBy,
            paid: paidConfirmed,
            pending: paidPending,
            profiles: profiles,
          ),
          const SizedBox(height: 6),

          // ---------------------------------------------------- summary
          Card(
            color: t.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Avatar(payer, size: 52),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${bill.paidBy == me ? 'You' : payer.displayName} paid', style: t.textTheme.titleMedium),
                        Text(
                          money(fromCents(split.totalCents)),
                          style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                  ),
                  Chip(
                    label: Text(bill.isOpen ? 'Open' : 'Settled'),
                    avatar: Icon(bill.isOpen ? Icons.lock_open_rounded : Icons.check_circle_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ),
          if (!bill.isOpen)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('This session is closed. Nothing can be changed.', style: t.textTheme.bodyLarge),
            ),

          // ---------------------------------------------------- add items
          if (canEditItems) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _scan(context, bill, items.length),
                    icon: const Icon(Icons.document_scanner_rounded),
                    label: const Text('Scan receipt'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _editItem(context, bill, null, items.length),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add item'),
                  ),
                ),
              ],
            ),
          ],

          // ---------------------------------------------------- ambagan
          if (bill.isOpen && (isCreator || isHead) && items.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AmbaganScreen(billId: bill.id, people: people),
                ),
              ),
              icon: const Icon(Icons.group_add_rounded),
              label: const Text("Choose who's in the ambagan"),
            ),
          ],

          // ---------------------------------------------------- items
          SectionTitle('Items (${items.length})'),
          if (items.isEmpty)
            Text(
              canEditItems ? 'Scan the receipt or add items one by one.' : 'No items yet.',
              style: t.textTheme.bodyLarge,
            )
          else ...[
            if (bill.isOpen)
              Text(
                'Tap the faces to change who had an item. Use Unpaid ▾ to pay for your share.',
                style: t.textTheme.bodyLarge,
              ),
            if (split.unclaimedCents > 0)
              Card(
                color: t.colorScheme.tertiaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.info_rounded),
                  title: Text('${money(fromCents(split.unclaimedCents))} of items has no one ticked yet'),
                ),
              ),
            for (final it in items)
              _ItemCard(
                item: it,
                people: people,
                sharers: sharersOf[it.id] ?? const [],
                profiles: profiles,
                canToggle: canEditDebtOf,
                onToggle: (uid, on) => attempt(context, () => repo.setShare(bill.id, it.id, uid, on)),
                onEdit: canEditItems ? () => _editItem(context, bill, it, items.length) : null,
                attachments: [
                  for (final x in attachments)
                    if (x.itemId == it.id) x,
                ],
                onAttach: bill.isOpen ? () => _attachReceipt(context, bill, it) : null,
                canRemoveAttachment: (x) => bill.isOpen && (x.uploadedBy == me || isCreator || isHead),
                myStatus: _myItemStatus(bill, it, sharersOf[it.id] ?? const [], payments, split),
                myPayment: payments.where((p) => p.itemId == it.id && p.fromUser == me).firstOrNull,
                canChangeStatus: canEditDebtOf(me),
                onMarkPaid: () =>
                    _payItem(context, bill, it, itemShares(toCents(it.price), sharersOf[it.id] ?? const [])[me] ?? 0),
                onMarkUnpaid: () => _unpayItem(context, it, payments),
                approverName: _approverName(),
              ),
          ],

          // ---------------------------------------------------- who pays what
          if (split.shareOf.isNotEmpty) ...[
            const SectionTitle('Who pays what'),
            for (final uid in split.shareOf.keys)
              _PersonRow(
                person: profiles.of(uid),
                isPayer: uid == bill.paidBy,
                shareCents: split.shareOf[uid]!,
                paidCents: paidConfirmed[uid] ?? 0,
                pendingCents: paidPending[uid] ?? 0,
                leftCents: split.owed[uid] ?? 0,
                onPay: (split.owed[uid] ?? 0) > 0 && canEditDebtOf(uid)
                    ? () => _pay(context, bill, uid, math.max(0, split.owed[uid]! - (paidPending[uid] ?? 0)))
                    : null,
              ),
          ],

          // ---------------------------------------------------- payments
          if (payments.isNotEmpty) ...[
            const SectionTitle('Payments'),
            for (final pay in payments)
              _PaymentRow(
                payment: pay,
                profiles: profiles,
                canConfirm: bill.isOpen && !pay.confirmed && isHead,
                canDelete: bill.isOpen && !pay.confirmed && (pay.fromUser == me || isHead),
                itemName: pay.itemId == null ? null : items.where((x) => x.id == pay.itemId).firstOrNull?.name,
                approverName: _approverName(),
              ),
          ],

          // ---------------------------------------------------- receipt
          if (bill.receiptText != null || bill.receiptPath != null) ...[
            const SectionTitle('Receipt'),
            Card(
              child: ExpansionTile(
                shape: const Border(),
                leading: const Icon(Icons.receipt_rounded),
                title: const Text('Show receipt text'),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  if (bill.receiptText != null)
                    SelectableText(bill.receiptText!, style: const TextStyle(fontFamily: 'monospace', fontSize: 15)),
                  if (bill.receiptPath != null)
                    TextButton.icon(
                      onPressed: () => _showImage(context, 'receipts', bill.receiptPath!),
                      icon: const Icon(Icons.image_rounded),
                      label: const Text('See photo'),
                    ),
                ],
              ),
            ),
          ],

          // ---------------------------------------------------- close
          if (isCreator) ...[
            const SizedBox(height: 24),
            if (bill.isOpen)
              FilledButton.icon(
                onPressed: () => _close(context, bill, split),
                icon: const Icon(Icons.check_circle_rounded),
                label: const Text('Everyone has paid - close session'),
              )
            else
              OutlinedButton.icon(
                onPressed: () => attempt(context, () => repo.setBillOpen(bill.id, true)),
                icon: const Icon(Icons.lock_open_rounded),
                label: const Text('Reopen session'),
              ),
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ actions

  Future<void> _scan(BuildContext context, Bill bill, int itemCount) async {
    final image = await pickPhoto(context, title: 'Scan a receipt');
    if (image == null || !context.mounted) return;
    final result = await Navigator.push<ScanResult>(
      context,
      MaterialPageRoute(builder: (_) => ScanReviewScreen(image: image)),
    );
    if (result == null || !context.mounted) return;
    await attempt(context, () async {
      await repo.addItems(bill.id, result.items, startPosition: itemCount);
      String? path;
      try {
        path = await repo.uploadReceipt(group.id, image);
      } catch (_) {
        // The photo is a nice-to-have; the items are what matter.
      }
      await repo.updateBill(bill.id, receiptText: result.lines.join('\n'), receiptPath: path);
    });
  }

  Future<void> _editItem(BuildContext context, Bill bill, BillItem? item, int itemCount) async {
    final name = TextEditingController(text: item?.name);
    final price = TextEditingController(text: item == null ? '' : money(item.price));
    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item == null ? 'Add item' : 'Change item'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: item == null,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(ctx).textTheme.titleLarge,
              decoration: const InputDecoration(labelText: 'What is it?'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: Theme.of(ctx).textTheme.titleLarge,
              decoration: const InputDecoration(labelText: 'Price'),
            ),
          ],
        ),
        actions: [
          if (item != null)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'delete'),
              style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
              child: const Text('Delete'),
            ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: Text(item == null ? 'Add' : 'Save')),
        ],
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'delete') {
      await attempt(context, () => repo.deleteItem(item!.id));
      return;
    }
    final p = parseMoneyInput(price.text);
    if (name.text.trim().isEmpty || p == null || p < 0) {
      showError(context, 'Please type a name and a price like 12.50');
      return;
    }
    await attempt(context, () async {
      if (item == null) {
        await repo.addItems(bill.id, [(name: name.text.trim(), price: p)], startPosition: itemCount);
      } else {
        await repo.updateItem(item.id, name: name.text.trim(), price: p);
      }
    });
  }

  Future<void> _pay(BuildContext context, Bill bill, String from, int suggestedCents) async {
    final res = await showDialog<({double amount, String? method, XFile? proof})>(
      context: context,
      builder: (_) => _PayDialog(
        from: repo.profiles.value.of(from),
        to: repo.profiles.value.of(bill.paidBy),
        suggested: fromCents(suggestedCents),
        requireProof: group.requireProof,
        methods: bill.paymentMethods,
      ),
    );
    if (res == null || !context.mounted) return;
    final ok = await attempt(
      context,
      () => repo.recordPayment(
        groupId: group.id,
        billId: bill.id,
        from: from,
        to: bill.paidBy,
        amount: res.amount,
        method: res.method,
        proof: res.proof,
      ),
    );
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment saved.${_approvalNote()}')));
    }
  }

  Future<void> _close(BuildContext context, Bill bill, BillSplit split) async {
    final owing = split.owed.values.fold(0, (a, b) => a + b);
    final message = owing > 0
        ? 'Some people still owe ${money(fromCents(owing))} in total. Close anyway?'
        : split.unclaimedCents > 0
        ? 'Some items are not ticked for anyone. Close anyway?'
        : 'Everyone has paid. The session will be locked.';
    if (await confirm(context, title: 'Close this session?', message: message, action: 'Close session') &&
        context.mounted) {
      await attempt(context, () => repo.setBillOpen(bill.id, false));
    }
  }

  /// Your status for your share of [item]: null if you didn't have it or you
  /// paid the bill. Settling the whole session counts as paid for every item.
  _ItemPayStatus? _myItemStatus(
    Bill bill,
    BillItem item,
    List<String> sharers,
    List<Payment> payments,
    BillSplit split,
  ) {
    final me = repo.me;
    if (!sharers.contains(me) || bill.paidBy == me) return null;
    if ((split.shareOf[me] ?? 0) > 0 && !split.owed.containsKey(me)) return _ItemPayStatus.paid;
    for (final p in payments) {
      if (p.itemId == item.id && p.fromUser == me) {
        return p.confirmed ? _ItemPayStatus.paid : _ItemPayStatus.waiting;
      }
    }
    return _ItemPayStatus.unpaid;
  }

  /// Who approves payments here: "you" if you're the head.
  String _approverName() => group.headId == repo.me ? 'you' : repo.profiles.value.of(group.headId).displayName;

  /// Added after "Payment saved." to say what happens next.
  String _approvalNote() {
    if (!group.paymentsNeedApproval) return '';
    if (group.headId == repo.me) return ' Confirm it once the money arrives.';
    return ' ${_approverName()} will confirm it.';
  }

  Future<void> _payItem(BuildContext context, Bill bill, BillItem item, int shareCents) async {
    final res = await showDialog<({double amount, String? method, XFile? proof})>(
      context: context,
      builder: (_) => _PayDialog(
        from: repo.profiles.value.of(repo.me),
        to: repo.profiles.value.of(bill.paidBy),
        suggested: fromCents(shareCents),
        requireProof: group.requireProof,
        methods: bill.paymentMethods,
        forItem: item.name,
      ),
    );
    if (res == null || !context.mounted) return;
    final ok = await attempt(
      context,
      () => repo.recordPayment(
        groupId: group.id,
        billId: bill.id,
        from: repo.me,
        to: bill.paidBy,
        amount: res.amount,
        method: res.method,
        itemId: item.id,
        proof: res.proof,
      ),
    );
    if (ok && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Marked ${item.name} as paid.${_approvalNote()}')));
    }
  }

  Future<void> _unpayItem(BuildContext context, BillItem item, List<Payment> payments) async {
    final mine = [
      for (final p in payments)
        if (p.itemId == item.id && p.fromUser == repo.me && !p.confirmed) p,
    ];
    if (mine.isEmpty) return;
    final ok = await confirm(
      context,
      title: 'Mark ${item.name} as unpaid?',
      message: 'This removes the payment you recorded for it.',
      action: 'Mark unpaid',
    );
    if (ok && context.mounted) await attempt(context, () => repo.deletePayment(mine.first.id));
  }

  Future<void> _attachReceipt(BuildContext context, Bill bill, BillItem item) async {
    final image = await pickPhoto(context, title: 'Receipt for ${item.name}');
    if (image == null || !context.mounted) return;
    final ok = await attempt(context, () => repo.attachItemReceipt(group.id, bill.id, item.id, image));
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Receipt added to ${item.name}.')));
    }
  }

  Future<void> _editMethods(BuildContext context, Bill bill) async {
    final methods = await editPaymentMethods(context, bill.paymentMethods);
    if (methods == null || !context.mounted) return;
    await attempt(context, () => repo.updateBill(bill.id, paymentMethods: methods));
  }

  Future<void> _rename(BuildContext context, Bill bill) async {
    final c = TextEditingController(text: bill.title);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename session'),
        content: TextField(controller: c, autofocus: true, style: Theme.of(ctx).textTheme.titleLarge),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (name != null && name.isNotEmpty && context.mounted) {
      await attempt(context, () => repo.updateBill(bill.id, title: name));
    }
  }

  Future<void> _delete(BuildContext context, Bill bill) async {
    final ok = await confirm(
      context,
      title: 'Delete "${bill.title}"?',
      message: 'Its items and payments will be deleted for everyone.',
      action: 'Delete',
    );
    if (!ok || !context.mounted) return;
    if (await attempt(context, () => repo.deleteBill(bill.id)) && context.mounted) Navigator.pop(context);
  }
}

Future<void> _showImage(BuildContext context, String bucket, String path, {Future<void> Function()? onRemove}) async {
  String? url;
  if (!await attempt(context, () async => url = await repo.signedUrl(bucket, path)) || !context.mounted) return;
  await showDialog(
    context: context,
    builder: (ctx) => Dialog(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: InteractiveViewer(child: Image.network(url!))),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onRemove != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Theme.of(ctx).colorScheme.error),
                  onPressed: () async {
                    final ok = await confirm(
                      ctx,
                      title: 'Remove this receipt?',
                      message: 'It will be removed for everyone.',
                      action: 'Remove',
                    );
                    if (!ok || !ctx.mounted) return;
                    if (await attempt(ctx, onRemove) && ctx.mounted) Navigator.pop(ctx);
                  },
                  child: const Text('Remove'),
                ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ],
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- widgets

/// Your payment status for your share of one item.
enum _ItemPayStatus { unpaid, waiting, paid }

// Pill colors from the design: red for unpaid, bright green for paid.
const _unpaidRed = Color(0xFFC94040);
const _paidGreen = Color(0xFF4CC94A);

class _ItemCard extends StatefulWidget {
  final BillItem item;
  final List<String> people;
  final List<String> sharers;
  final Map<String, Profile> profiles;
  final bool Function(String userId) canToggle;
  final void Function(String userId, bool on) onToggle;
  final VoidCallback? onEdit;
  final List<ItemAttachment> attachments;
  final VoidCallback? onAttach;
  final bool Function(ItemAttachment) canRemoveAttachment;

  /// Null when you have no share of this item (or you paid the bill).
  final _ItemPayStatus? myStatus;

  /// The payment you recorded for this item, if any.
  final Payment? myPayment;
  final bool canChangeStatus;
  final VoidCallback onMarkPaid;
  final VoidCallback onMarkUnpaid;

  /// Who confirms payments ("you" if that's you).
  final String approverName;

  const _ItemCard({
    required this.item,
    required this.people,
    required this.sharers,
    required this.profiles,
    required this.canToggle,
    required this.onToggle,
    required this.attachments,
    required this.canRemoveAttachment,
    required this.myStatus,
    required this.myPayment,
    required this.canChangeStatus,
    required this.onMarkPaid,
    required this.onMarkUnpaid,
    required this.approverName,
    this.onEdit,
    this.onAttach,
  });

  @override
  State<_ItemCard> createState() => _ItemCardState();
}

class _ItemCardState extends State<_ItemCard> {
  @override
  Widget build(BuildContext context) {
    final w = widget;
    final t = Theme.of(context);
    final canEditSharers = w.people.any(w.canToggle);
    final status = w.myStatus;
    final method = w.myPayment?.method;
    final hasReceipts = w.attachments.isNotEmpty;
    final proof = w.myPayment?.proofPath;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: t.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ------------------------------------------ left: name, each, faces
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Flexible(
                        child: Text(w.item.name, style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                      if (hasReceipts || w.onAttach != null)
                        IconButton(
                          tooltip: hasReceipts ? 'See the receipt' : 'Attach a receipt',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => hasReceipts ? _openReceipts(context) : w.onAttach!(),
                          icon: Icon(hasReceipts ? Icons.open_in_new_rounded : Icons.attach_file_rounded),
                        ),
                      if (w.onEdit != null)
                        IconButton(
                          tooltip: 'Change item',
                          visualDensity: VisualDensity.compact,
                          onPressed: w.onEdit,
                          icon: const Icon(Icons.edit_rounded, size: 20),
                        ),
                    ],
                  ),
                  if (w.sharers.isNotEmpty)
                    Text('₱${money(w.item.price / w.sharers.length)} each', style: t.textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  _FaceGroup(
                    ids: w.sharers,
                    profiles: w.profiles,
                    onTap: canEditSharers ? () => _chooseSharers(context) : null,
                  ),
                ],
              ),
            ),

            // ------------------------------------------ right: price, pills
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('₱${money(w.item.price)}', style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                if (status != null) ...[
                  const SizedBox(height: 10),
                  _StatusButton(
                    status: status,
                    enabled: w.canChangeStatus,
                    onPaid: w.onMarkPaid,
                    onUnpaid: w.onMarkUnpaid,
                  ),
                  if (status != _ItemPayStatus.unpaid && (method != null || proof != null))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (method != null) Text(method, style: t.textTheme.bodyLarge),
                          if (method != null && proof != null) Text('  |  ', style: t.textTheme.bodyLarge),
                          if (proof != null)
                            Semantics(
                              link: true,
                              child: InkWell(
                                onTap: () => _showImage(context, 'proofs', proof),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Text(
                                    'Receipt',
                                    style: t.textTheme.bodyLarge?.copyWith(decoration: TextDecoration.underline),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (status == _ItemPayStatus.waiting)
                    Text('Waiting for ${w.approverName} to confirm', style: t.textTheme.bodySmall),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _uploader(ItemAttachment a) => a.uploadedBy == repo.me ? 'you' : widget.profiles.of(a.uploadedBy).displayName;

  /// One receipt opens straight away; several (or adding more) get a list.
  Future<void> _openReceipts(BuildContext context) async {
    final w = widget;
    if (w.attachments.length == 1 && w.onAttach == null) return _openAttachment(context, w.attachments.single);
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('Receipts for ${w.item.name}', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            for (var n = 0; n < w.attachments.length; n++)
              ListTile(
                leading: const Icon(Icons.receipt_rounded),
                title: Text(w.attachments.length == 1 ? 'Receipt' : 'Receipt ${n + 1}'),
                subtitle: Text('Added by ${_uploader(w.attachments[n])}'),
                onTap: () {
                  Navigator.pop(ctx);
                  _openAttachment(context, w.attachments[n]);
                },
              ),
            if (w.onAttach != null)
              ListTile(
                leading: const Icon(Icons.add_a_photo_rounded),
                title: const Text('Add another receipt'),
                onTap: () {
                  Navigator.pop(ctx);
                  w.onAttach!();
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAttachment(BuildContext context, ItemAttachment a) => _showImage(
    context,
    'receipts',
    a.path,
    onRemove: widget.canRemoveAttachment(a) ? () => repo.deleteAttachment(a.id) : null,
  );

  /// Bottom sheet with a checkbox per person. Changes save as you tap.
  Future<void> _chooseSharers(BuildContext context) {
    final w = widget;
    final picked = {...w.sharers};
    return showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          void set(String uid, bool on) {
            setSheet(() => on ? picked.add(uid) : picked.remove(uid));
            w.onToggle(uid, on);
          }

          final allOn = w.people.every(picked.contains);
          final everyoneCanToggle = w.people.every(w.canToggle);
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('Who had ${w.item.name}?', style: Theme.of(ctx).textTheme.titleLarge),
                  ),
                  for (final uid in w.people)
                    CheckboxListTile(
                      value: picked.contains(uid),
                      onChanged: w.canToggle(uid) ? (v) => set(uid, v ?? false) : null,
                      secondary: Avatar(w.profiles.of(uid), size: 40),
                      title: Text(uid == repo.me ? 'Me' : w.profiles.of(uid).displayName),
                    ),
                  if (everyoneCanToggle && w.people.length > 2)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: OutlinedButton.icon(
                        onPressed: () {
                          for (final uid in w.people) {
                            if (picked.contains(uid) == allOn) set(uid, !allOn);
                          }
                        },
                        icon: Icon(allOn ? Icons.remove_done_rounded : Icons.done_all_rounded),
                        label: Text(allOn ? 'Nobody' : 'Everyone'),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Avatars of who had an item, overlapping like a stack. Tap to change.
class _FaceGroup extends StatelessWidget {
  final List<String> ids;
  final Map<String, Profile> profiles;
  final VoidCallback? onTap;

  const _FaceGroup({required this.ids, required this.profiles, this.onTap});

  static const _size = 34.0, _step = 22.0, _maxShown = 6;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (ids.isEmpty) {
      return TextButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Who had it?'),
      );
    }
    // Put "me" first so you can spot yourself.
    final ordered = [
      if (ids.contains(repo.me)) repo.me,
      for (final id in ids)
        if (id != repo.me) id,
    ];
    final shown = ordered.take(_maxShown).toList();
    final extra = ordered.length - shown.length;
    final count = shown.length + (extra > 0 ? 1 : 0);
    final names = ids.map((id) => id == repo.me ? 'you' : profiles.of(id).displayName).join(', ');
    return Semantics(
      button: onTap != null,
      label: 'Had this: $names.${onTap != null ? ' Tap to change.' : ''}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: SizedBox(
            width: _size + _step * (count - 1),
            height: _size,
            child: Stack(
              children: [
                for (var i = 0; i < shown.length; i++)
                  Positioned(
                    left: _step * i,
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: t.colorScheme.surfaceContainerLow, width: 2),
                      ),
                      child: Avatar(profiles.of(shown[i]), size: _size - 4, ring: shown[i] == repo.me),
                    ),
                  ),
                if (extra > 0)
                  Positioned(
                    left: _step * shown.length,
                    child: CircleAvatar(
                      radius: _size / 2,
                      backgroundColor: t.colorScheme.secondaryContainer,
                      child: Text('+$extra', style: t.textTheme.labelLarge),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A rounded pill with a label and a ▼.
class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  final bool showArrow;
  final IconData? icon;

  const _Pill({required this.label, required this.color, this.showArrow = true, this.icon});

  @override
  Widget build(BuildContext context) {
    const textColor = Colors.white;
    return Container(
      constraints: const BoxConstraints(minHeight: 48, minWidth: 116),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Color.lerp(color, Colors.black, 0.25)!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: textColor), const SizedBox(width: 6)],
          Text(
            label,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: textColor, fontWeight: FontWeight.w800),
          ),
          if (showArrow) ...[
            const SizedBox(width: 10),
            Icon(Icons.arrow_drop_down_rounded, color: textColor, size: 28),
          ],
        ],
      ),
    );
  }
}

/// Red "Unpaid ▾" / green "Paid ▾" pill that opens Unpaid / Paid.
class _StatusButton extends StatelessWidget {
  final _ItemPayStatus status;
  final bool enabled;
  final VoidCallback onPaid;
  final VoidCallback onUnpaid;

  const _StatusButton({required this.status, required this.enabled, required this.onPaid, required this.onUnpaid});

  @override
  Widget build(BuildContext context) {
    // Paid-and-confirmed can't be undone from here.
    final canOpen = enabled && status != _ItemPayStatus.paid;
    final pill = switch (status) {
      _ItemPayStatus.unpaid => _Pill(label: 'Unpaid', color: _unpaidRed, showArrow: canOpen),
      _ItemPayStatus.waiting => _Pill(
        label: 'Paid',
        color: _paidGreen,
        icon: Icons.hourglass_top_rounded,
        showArrow: canOpen,
      ),
      _ItemPayStatus.paid => _Pill(label: 'Paid', color: _paidGreen, icon: Icons.check_rounded, showArrow: false),
    };
    if (!canOpen) return Semantics(label: 'Your share: ${status.name}', child: pill);
    return PopupMenuButton<_ItemPayStatus>(
      tooltip: 'Mark your share as paid',
      onSelected: (v) {
        if (v == _ItemPayStatus.paid && status == _ItemPayStatus.unpaid) onPaid();
        if (v == _ItemPayStatus.unpaid && status == _ItemPayStatus.waiting) onUnpaid();
      },
      itemBuilder: (_) => [
        CheckedPopupMenuItem(
          value: _ItemPayStatus.unpaid,
          checked: status == _ItemPayStatus.unpaid,
          child: const Text('Unpaid'),
        ),
        CheckedPopupMenuItem(
          value: _ItemPayStatus.paid,
          checked: status != _ItemPayStatus.unpaid,
          child: const Text('Paid'),
        ),
      ],
      child: pill,
    );
  }
}

class _PersonRow extends StatelessWidget {
  final Profile person;
  final bool isPayer;
  final int shareCents, paidCents, pendingCents, leftCents;
  final VoidCallback? onPay;

  const _PersonRow({
    required this.person,
    required this.isPayer,
    required this.shareCents,
    required this.paidCents,
    required this.pendingCents,
    required this.leftCents,
    this.onPay,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final you = person.id == repo.me;
    final String status;
    if (isPayer) {
      status = 'Paid the bill';
    } else if (leftCents == 0) {
      status = 'All paid ✓';
    } else if (pendingCents > 0) {
      status = '${money(fromCents(leftCents))} left · ${money(fromCents(pendingCents))} waiting to be confirmed';
    } else {
      status = '${money(fromCents(leftCents))} left to pay';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Avatar(person, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${you ? 'You' : person.displayName} · ${money(fromCents(shareCents))}',
                    style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    status,
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: leftCents == 0 ? t.colorScheme.primary : t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (onPay != null)
              FilledButton(
                onPressed: onPay,
                style: FilledButton.styleFrom(minimumSize: const Size(80, 48)),
                child: Text(you ? 'I paid' : 'Paid'),
              ),
          ],
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  final Payment payment;
  final Map<String, Profile> profiles;
  final bool canConfirm, canDelete;

  /// Set when the payment covers a single item.
  final String? itemName;

  /// Who confirms payments ("you" if that's you).
  final String approverName;

  const _PaymentRow({
    required this.payment,
    required this.profiles,
    required this.canConfirm,
    required this.canDelete,
    required this.approverName,
    this.itemName,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    String name(String id) => id == repo.me ? 'You' : profiles.of(id).displayName;
    final h = HatilyColors.of(context);
    // Money leaving you is red, money coming to you is green.
    final out = payment.fromUser == repo.me, inc = payment.toUser == repo.me;
    final (icon, fg, bg, sign) = out
        ? (Icons.arrow_circle_up_rounded, h.negative, h.negativeSoft, '-')
        : inc
        ? (Icons.add_circle_outline_rounded, h.positive, h.positiveSoft, '+')
        : (Icons.swap_horiz_rounded, t.colorScheme.onSurface, t.colorScheme.primaryContainer, '');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: bg,
                  child: Icon(icon, color: fg, size: 22),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${name(payment.fromUser)} paid ${inc ? 'you' : profiles.of(payment.toUser).displayName}',
                        style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [if (itemName != null) 'for $itemName', _when(payment.createdAt)].join(' · '),
                        style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Text(
                  '$sign₱${money(payment.amount)}',
                  style: t.textTheme.titleMedium?.copyWith(color: fg, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Chip(
                  avatar: Icon(payment.confirmed ? Icons.verified_rounded : Icons.hourglass_top_rounded, size: 18),
                  label: Text(payment.confirmed ? 'Confirmed' : 'Waiting for $approverName to confirm'),
                ),
                if (payment.method != null)
                  Chip(avatar: const Icon(Icons.payments_rounded, size: 18), label: Text(payment.method!)),
                if (payment.proofPath != null)
                  TextButton.icon(
                    onPressed: () => _showImage(context, 'proofs', payment.proofPath!),
                    icon: const Icon(Icons.image_rounded),
                    label: const Text('See proof'),
                  ),
                if (canConfirm)
                  FilledButton.tonal(
                    onPressed: () => attempt(context, () => repo.confirmPayment(payment.id)),
                    child: const Text('Yes, I got it'),
                  ),
                if (canDelete)
                  TextButton(
                    onPressed: () async {
                      if (await confirm(
                            context,
                            title: 'Remove this payment?',
                            message: 'It has not been confirmed yet.',
                            action: 'Remove',
                          ) &&
                          context.mounted) {
                        await attempt(context, () => repo.deletePayment(payment.id));
                      }
                    },
                    child: const Text('Remove'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PayDialog extends StatefulWidget {
  final Profile from, to;
  final double suggested;
  final bool requireProof;
  final List<String> methods;

  /// Paying for one item: the amount is that item's share and can't change.
  final String? forItem;

  const _PayDialog({
    required this.from,
    required this.to,
    required this.suggested,
    required this.requireProof,
    required this.methods,
    this.forItem,
  });

  @override
  State<_PayDialog> createState() => _PayDialogState();
}

class _PayDialogState extends State<_PayDialog> {
  late final _amount = TextEditingController(text: money(widget.suggested));
  XFile? _proof;
  String? _error;
  // With only one way to pay there's nothing to choose.
  late String? _method = widget.methods.length == 1 ? widget.methods.single : null;
  String? _methodError;

  void _submit() {
    final a = parseMoneyInput(_amount.text);
    if (a == null || a <= 0) {
      setState(() => _error = 'Type an amount like 12.50');
      return;
    }
    if (widget.requireProof && _proof == null) {
      setState(() => _error = 'This group needs a photo of the payment');
      return;
    }
    if (widget.methods.isNotEmpty && _method == null) {
      setState(() => _methodError = 'Choose how it was paid');
      return;
    }
    Navigator.pop(context, (amount: a, method: _method, proof: _proof));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final fromName = widget.from.id == repo.me ? 'You' : widget.from.displayName;
    final toName = widget.to.id == repo.me ? 'you' : widget.to.displayName;
    return AlertDialog(
      title: Text(widget.forItem == null ? '$fromName paid $toName' : 'Pay for ${widget.forItem}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _amount,
              readOnly: widget.forItem != null,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: t.textTheme.headlineSmall,
              decoration: InputDecoration(
                labelText: widget.forItem == null ? 'How much?' : 'Your share, paid to $toName',
                errorText: _error,
              ),
            ),
            if (widget.methods.isNotEmpty) ...[
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _method,
                isExpanded: true,
                style: t.textTheme.titleMedium?.copyWith(color: t.colorScheme.onSurface),
                decoration: InputDecoration(labelText: 'How did you pay?', errorText: _methodError),
                items: [for (final m in widget.methods) DropdownMenuItem(value: m, child: Text(m))],
                onChanged: (v) => setState(() {
                  _method = v;
                  _methodError = null;
                }),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              widget.requireProof ? 'Proof of payment (needed)' : 'Proof of payment (optional)',
              style: t.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (_proof != null)
              ClipRRect(borderRadius: BorderRadius.circular(12), child: XFileImage(_proof!, height: 160)),
            OutlinedButton.icon(
              onPressed: () async {
                final f = await pickPhoto(context, title: 'Add proof of payment');
                if (f != null) {
                  setState(() {
                    _proof = f;
                    _error = null;
                  });
                }
              },
              icon: const Icon(Icons.add_a_photo_rounded),
              label: Text(_proof == null ? 'Add photo or screenshot' : 'Change photo'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Save payment')),
      ],
    );
  }
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "12 Aug 2026 19:23" in local time.
String _when(DateTime d) {
  final l = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${l.day} ${_months[l.month - 1]} ${l.year} ${two(l.hour)}:${two(l.minute)}';
}
