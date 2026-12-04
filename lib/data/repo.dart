import 'dart:async';
import 'package:cross_file/cross_file.dart';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../logic/split_calculator.dart';
import '../models/models.dart';

/// All reads and writes to Supabase. Screens listen to the streams, which
/// update live as other group members make changes.
class Repo {
  Repo._();
  static final instance = Repo._();

  SupabaseClient get _db => Supabase.instance.client;

  String get me => _db.auth.currentUser!.id;

  /// Every person gets a silent anonymous account: no email or password to
  /// remember. Their name and avatar are what others see.
  Future<void> ensureSignedIn() async {
    if (_db.auth.currentSession == null) await _db.auth.signInAnonymously();
  }

  // ------------------------------------------------------------ profiles

  /// Me plus everyone I share a group with, keyed by id. Kept live.
  final profiles = ValueNotifier<Map<String, Profile>>(const {});
  StreamSubscription? _profilesSub, _membershipSub;

  /// Starts syncing [profiles]. The profiles query is restarted whenever any
  /// group membership changes, because a newcomer's profile row itself
  /// doesn't change when they join and so would never arrive on its own.
  void startProfileSync() {
    _membershipSub?.cancel();
    _membershipSub = _db
        .from('group_members')
        .stream(primaryKey: ['group_id', 'user_id'])
        .listen((_) => _restartProfiles());
    _restartProfiles();
  }

  void _restartProfiles() {
    _profilesSub?.cancel();
    _profilesSub = _db.from('profiles').stream(primaryKey: ['id']).listen((rows) {
      profiles.value = {for (final r in rows) r['id'] as String: Profile.fromMap(r)};
    });
  }

  Future<Profile> myProfile() async => Profile.fromMap(await _db.from('profiles').select().eq('id', me).single());

  Future<void> updateProfile({String? name, String? emoji, int? color, XFile? photo, bool removePhoto = false}) async {
    final patch = <String, dynamic>{'updated_at': DateTime.now().toIso8601String()};
    if (name != null) patch['display_name'] = name.trim();
    if (emoji != null) patch['avatar_emoji'] = emoji;
    if (color != null) patch['avatar_color'] = color;
    if (removePhoto) patch['avatar_path'] = null;
    if (photo != null) {
      final path = '$me/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _upload('avatars', path, photo);
      patch['avatar_path'] = path;
    }
    await _db.from('profiles').update(patch).eq('id', me);
  }

  String avatarUrl(String path) => _db.storage.from('avatars').getPublicUrl(path);

  // ------------------------------------------------------------ groups

  Stream<List<Group>> myGroups() => _db
      .from('groups')
      .stream(primaryKey: ['id'])
      .order('created_at', ascending: false)
      .map((rows) => rows.map(Group.fromMap).toList());

  Stream<Group?> group(String id) => _db
      .from('groups')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((rows) => rows.isEmpty ? null : Group.fromMap(rows.first));

  Future<Group> createGroup(String name) async =>
      Group.fromMap(await _db.from('groups').insert({'name': name.trim(), 'head_id': me}).select().single());

  Future<String> joinGroup(String code) async => await _db.rpc('join_group', params: {'code': code}) as String;

  Future<void> updateGroup(
    String id, {
    String? name,
    DebtPolicy? policy,
    bool? requireProof,
    bool? paymentsNeedApproval,
  }) async {
    await _db
        .from('groups')
        .update({
          'name': ?name,
          if (policy != null) 'debt_policy': policy == DebtPolicy.headOnly ? 'head_only' : 'members',
          'require_proof': ?requireProof,
          'payments_need_approval': ?paymentsNeedApproval,
        })
        .eq('id', id);
  }

  Future<void> deleteGroup(String id) => _db.from('groups').delete().eq('id', id);

  Stream<List<String>> memberIds(String groupId) => _db
      .from('group_members')
      .stream(primaryKey: ['group_id', 'user_id'])
      .eq('group_id', groupId)
      .order('joined_at')
      .map((rows) => rows.map((r) => r['user_id'] as String).toList());

  Future<void> removeMember(String groupId, String userId) =>
      _db.from('group_members').delete().eq('group_id', groupId).eq('user_id', userId);

  // ------------------------------------------------------------ bills

  Stream<List<Bill>> bills(String groupId) => _db
      .from('bills')
      .stream(primaryKey: ['id'])
      .eq('group_id', groupId)
      .order('created_at', ascending: false)
      .map((rows) => rows.map(Bill.fromMap).toList());

  Stream<Bill?> bill(String id) => _db
      .from('bills')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((rows) => rows.isEmpty ? null : Bill.fromMap(rows.first));

  Future<Bill> createBill(
    String groupId,
    String title,
    String paidBy, {
    List<String> paymentMethods = const [],
  }) async => Bill.fromMap(
    await _db
        .from('bills')
        .insert({
          'group_id': groupId,
          'title': title.trim(),
          'created_by': me,
          'paid_by': paidBy,
          'payment_methods': paymentMethods,
        })
        .select()
        .single(),
  );

  Future<void> updateBill(
    String id, {
    String? title,
    String? paidBy,
    String? receiptText,
    String? receiptPath,
    List<String>? paymentMethods,
  }) => _db
      .from('bills')
      .update({
        'title': ?title,
        'paid_by': ?paidBy,
        'receipt_text': ?receiptText,
        'receipt_path': ?receiptPath,
        'payment_methods': ?paymentMethods,
      })
      .eq('id', id);

  Future<void> setBillOpen(String id, bool open) => _db
      .from('bills')
      .update({'status': open ? 'open' : 'closed', 'closed_at': open ? null : DateTime.now().toIso8601String()})
      .eq('id', id);

  Future<void> deleteBill(String id) => _db.from('bills').delete().eq('id', id);

  Future<String> uploadReceipt(String groupId, XFile image) async {
    final path = '$groupId/receipt_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _upload('receipts', path, image);
    return path;
  }

  /// Uploads image bytes; works the same on web, phones and desktop.
  Future<void> _upload(String bucket, String path, XFile file) async {
    await _db.storage
        .from(bucket)
        .uploadBinary(
          path,
          await file.readAsBytes(),
          fileOptions: FileOptions(contentType: file.mimeType ?? 'image/jpeg'),
        );
  }

  Future<String> signedUrl(String bucket, String path) => _db.storage.from(bucket).createSignedUrl(path, 60 * 60);

  // ------------------------------------------------------------ items

  Stream<List<BillItem>> items(String billId) => _db
      .from('bill_items')
      .stream(primaryKey: ['id'])
      .eq('bill_id', billId)
      .order('position')
      .map((rows) => rows.map(BillItem.fromMap).toList());

  Future<void> addItems(String billId, List<({String name, double price})> items, {int startPosition = 0}) async {
    if (items.isEmpty) return;
    await _db.from('bill_items').insert([
      for (var i = 0; i < items.length; i++)
        {'bill_id': billId, 'name': items[i].name, 'price': items[i].price, 'position': startPosition + i},
    ]);
  }

  Future<void> updateItem(String id, {String? name, double? price}) =>
      _db.from('bill_items').update({'name': ?name, 'price': ?price}).eq('id', id);

  Future<void> deleteItem(String id) => _db.from('bill_items').delete().eq('id', id);

  Stream<List<ItemShare>> shares(String billId) => _db
      .from('item_shares')
      .stream(primaryKey: ['item_id', 'user_id'])
      .eq('bill_id', billId)
      .map((rows) => rows.map(ItemShare.fromMap).toList());

  Future<void> setShare(String billId, String itemId, String userId, bool on) async {
    if (on) {
      await _db.from('item_shares').upsert({'item_id': itemId, 'bill_id': billId, 'user_id': userId});
    } else {
      await _db.from('item_shares').delete().eq('item_id', itemId).eq('user_id', userId);
    }
  }

  /// Adds or removes one person on several items at once.
  Future<void> setPersonOnItems(String billId, String userId, List<String> itemIds, bool on) async {
    if (itemIds.isEmpty) return;
    if (on) {
      await _db.from('item_shares').upsert([
        for (final id in itemIds) {'item_id': id, 'bill_id': billId, 'user_id': userId},
      ]);
    } else {
      await _db.from('item_shares').delete().eq('user_id', userId).inFilter('item_id', itemIds);
    }
  }

  /// Adds or removes several people on one item at once.
  Future<void> setPeopleOnItem(String billId, String itemId, List<String> userIds, bool on) async {
    if (userIds.isEmpty) return;
    if (on) {
      await _db.from('item_shares').upsert([
        for (final uid in userIds) {'item_id': itemId, 'bill_id': billId, 'user_id': uid},
      ]);
    } else {
      await _db.from('item_shares').delete().eq('item_id', itemId).inFilter('user_id', userIds);
    }
  }

  // ------------------------------------------------------------ item receipts

  Stream<List<ItemAttachment>> attachments(String billId) => _db
      .from('item_attachments')
      .stream(primaryKey: ['id'])
      .eq('bill_id', billId)
      .order('created_at')
      .map((rows) => rows.map(ItemAttachment.fromMap).toList());

  Future<void> attachItemReceipt(String groupId, String billId, String itemId, XFile image) async {
    final path = '$groupId/item_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _upload('receipts', path, image);
    await _db.from('item_attachments').insert({'item_id': itemId, 'bill_id': billId, 'path': path, 'uploaded_by': me});
  }

  Future<void> deleteAttachment(String id) => _db.from('item_attachments').delete().eq('id', id);

  // ------------------------------------------------------------ payments

  Stream<List<Payment>> payments(String billId) => _db
      .from('payments')
      .stream(primaryKey: ['id'])
      .eq('bill_id', billId)
      .order('created_at')
      .map((rows) => rows.map(Payment.fromMap).toList());

  Future<void> recordPayment({
    required String groupId,
    required String billId,
    required String from,
    required String to,
    required double amount,
    String? method,
    String? itemId,
    XFile? proof,
  }) async {
    String? proofPath;
    if (proof != null) {
      proofPath = '$groupId/proof_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await _upload('proofs', proofPath, proof);
    }
    await _db.from('payments').insert({
      'bill_id': billId,
      'from_user': from,
      'to_user': to,
      'amount': amount,
      'proof_path': proofPath,
      'method': ?method,
      'item_id': ?itemId,
      // Paying yourself back as the receiver needs no confirmation.
      'confirmed': to == me,
    });
  }

  Future<void> confirmPayment(String id) => _db.from('payments').update({'confirmed': true}).eq('id', id);

  Future<void> deletePayment(String id) => _db.from('payments').delete().eq('id', id);

  // ------------------------------------------------------------ group debts

  /// Who owes whom across all open bills in a group, netted per pair.
  Future<List<Debt>> groupDebts(String groupId) async {
    final rows = await _db
        .from('bills')
        .select(
          'id, paid_by, bill_items(id, price, item_shares(user_id)), payments(from_user, to_user, amount, confirmed)',
        )
        .eq('group_id', groupId)
        .eq('status', 'open');

    final debts = <Debt>[];
    for (final b in rows) {
      final paidBy = b['paid_by'] as String;
      final items = <String, int>{};
      final sharers = <String, List<String>>{};
      for (final i in b['bill_items'] as List) {
        items[i['id']] = toCents((i['price'] as num).toDouble());
        sharers[i['id']] = [for (final s in i['item_shares'] as List) s['user_id'] as String];
      }
      final paid = <String, int>{};
      for (final p in b['payments'] as List) {
        if (p['confirmed'] == true && p['to_user'] == paidBy) {
          paid[p['from_user']] = (paid[p['from_user']] ?? 0) + toCents((p['amount'] as num).toDouble());
        }
      }
      final split = splitBill(items: items, sharers: sharers, paidBy: paidBy, paid: paid);
      split.owed.forEach((person, cents) => debts.add(Debt(person, paidBy, cents)));
    }
    return netDebts(debts);
  }
}

final repo = Repo.instance;
