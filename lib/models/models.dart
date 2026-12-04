import 'package:flutter/material.dart';

double _num(dynamic v) => v is num ? v.toDouble() : double.parse(v.toString());

class Profile {
  final String id;
  final String displayName;
  final String avatarEmoji;
  final Color avatarColor;
  final String? avatarPath;

  const Profile({
    required this.id,
    required this.displayName,
    required this.avatarEmoji,
    required this.avatarColor,
    this.avatarPath,
  });

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
    id: m['id'],
    displayName: m['display_name'] ?? 'Friend',
    avatarEmoji: m['avatar_emoji'] ?? '🙂',
    avatarColor: Color(m['avatar_color'] ?? 0xFF4CAF50),
    avatarPath: m['avatar_path'],
  );

  static Profile unknown(String id) =>
      Profile(id: id, displayName: '…', avatarEmoji: '🙂', avatarColor: const Color(0xFF9E9E9E));
}

enum DebtPolicy { members, headOnly }

class Group {
  final String id;
  final String name;
  final String headId;
  final String inviteCode;
  final DebtPolicy debtPolicy;
  final bool requireProof;

  /// Payments wait for the head's OK; otherwise they count straight away.
  final bool paymentsNeedApproval;

  const Group({
    required this.id,
    required this.name,
    required this.headId,
    required this.inviteCode,
    required this.debtPolicy,
    required this.requireProof,
    this.paymentsNeedApproval = true,
  });

  factory Group.fromMap(Map<String, dynamic> m) => Group(
    id: m['id'],
    name: m['name'],
    headId: m['head_id'],
    inviteCode: m['invite_code'],
    debtPolicy: m['debt_policy'] == 'head_only' ? DebtPolicy.headOnly : DebtPolicy.members,
    requireProof: m['require_proof'] ?? false,
    paymentsNeedApproval: m['payments_need_approval'] ?? true,
  );
}

class Bill {
  final String id;
  final String groupId;
  final String title;
  final String createdBy;
  final String paidBy;
  final bool isOpen;
  final String? receiptText;
  final String? receiptPath;
  final DateTime createdAt;

  /// Ways of paying this session accepts, e.g. Cash, GCash. Empty = not asked.
  final List<String> paymentMethods;

  const Bill({
    required this.id,
    required this.groupId,
    required this.title,
    required this.createdBy,
    required this.paidBy,
    required this.isOpen,
    required this.createdAt,
    this.receiptText,
    this.receiptPath,
    this.paymentMethods = const [],
  });

  factory Bill.fromMap(Map<String, dynamic> m) => Bill(
    id: m['id'],
    groupId: m['group_id'],
    title: m['title'],
    createdBy: m['created_by'],
    paidBy: m['paid_by'],
    isOpen: m['status'] == 'open',
    receiptText: m['receipt_text'],
    receiptPath: m['receipt_path'],
    createdAt: DateTime.parse(m['created_at']),
    paymentMethods: [for (final x in (m['payment_methods'] as List?) ?? const []) x as String],
  );
}

class BillItem {
  final String id;
  final String billId;
  final String name;
  final double price;
  final int position;

  const BillItem({
    required this.id,
    required this.billId,
    required this.name,
    required this.price,
    required this.position,
  });

  factory BillItem.fromMap(Map<String, dynamic> m) => BillItem(
    id: m['id'],
    billId: m['bill_id'],
    name: m['name'],
    price: _num(m['price']),
    position: m['position'] ?? 0,
  );
}

class ItemShare {
  final String itemId;
  final String billId;
  final String userId;

  const ItemShare(this.itemId, this.billId, this.userId);

  factory ItemShare.fromMap(Map<String, dynamic> m) => ItemShare(m['item_id'], m['bill_id'], m['user_id']);
}

class Payment {
  final String id;
  final String billId;
  final String fromUser;
  final String toUser;
  final double amount;
  final String? proofPath;
  final String? method;

  /// Set when the payment covers one item rather than the whole session.
  final String? itemId;
  final bool confirmed;
  final DateTime createdAt;

  const Payment({
    required this.id,
    required this.billId,
    required this.fromUser,
    required this.toUser,
    required this.amount,
    required this.confirmed,
    required this.createdAt,
    this.proofPath,
    this.method,
    this.itemId,
  });

  factory Payment.fromMap(Map<String, dynamic> m) => Payment(
    id: m['id'],
    billId: m['bill_id'],
    fromUser: m['from_user'],
    toUser: m['to_user'],
    amount: _num(m['amount']),
    proofPath: m['proof_path'],
    method: m['method'],
    itemId: m['item_id'],
    confirmed: m['confirmed'] ?? false,
    createdAt: DateTime.parse(m['created_at']),
  );
}

/// A receipt photo attached to one item.
class ItemAttachment {
  final String id;
  final String itemId;
  final String billId;
  final String path;
  final String uploadedBy;

  const ItemAttachment({
    required this.id,
    required this.itemId,
    required this.billId,
    required this.path,
    required this.uploadedBy,
  });

  factory ItemAttachment.fromMap(Map<String, dynamic> m) => ItemAttachment(
    id: m['id'],
    itemId: m['item_id'],
    billId: m['bill_id'],
    path: m['path'],
    uploadedBy: m['uploaded_by'],
  );
}
