import '../utils/split_text.dart';

class TransactionModel {
  final String id;
  final String userId;
  final double amount;
  final String type; // 'income' or 'expense'
  final String category;
  final String? description;
  final String paymentMethod; // 'upi' or 'cash'
  final DateTime transactionDate;
  final DateTime createdAt;

  TransactionModel({
    required this.id,
    required this.userId,
    required this.amount,
    required this.type,
    required this.category,
    this.description,
    this.paymentMethod = 'upi',
    required this.transactionDate,
    required this.createdAt,
  });

  /// True for synthetic borrower split obligations (`split_borrower_*`).
  bool get isBorrowerSplit => SplitText.isBorrowerSplitId(id);

  /// True for payer split personal transactions (`Split: ...` or `paymentMethod == 'split'`).
  bool get isPayerSplit =>
      !isBorrowerSplit &&
      (SplitText.isExplicitSplitDescription(description) ||
          paymentMethod == 'split');

  /// True for either payer or borrower split entries.
  bool get isSplit => isBorrowerSplit || isPayerSplit;

  /// True for settlement reimbursement income entries.
  bool get isSettlementIncome =>
      type == 'income' && SplitText.isSettlementIncomeDescription(description);

  /// True for settlement repayment expense entries.
  bool get isSettlementExpense =>
      type == 'expense' &&
      SplitText.isSettlementExpenseDescription(description);

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      amount: (json['amount'] as num).toDouble(),
      type: json['type'] as String,
      category: json['category'] as String,
      description: json['description'] as String?,
      paymentMethod: (json['payment_method'] as String?) ?? 'upi',
      transactionDate: DateTime.parse(json['transaction_date'] as String),
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'amount': amount,
      'type': type,
      'category': category,
      'description': description,
      'payment_method': paymentMethod,
      'transaction_date': transactionDate.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  TransactionModel copyWith({
    String? id,
    String? userId,
    double? amount,
    String? type,
    String? category,
    String? description,
    String? paymentMethod,
    DateTime? transactionDate,
    DateTime? createdAt,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      category: category ?? this.category,
      description: description ?? this.description,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      transactionDate: transactionDate ?? this.transactionDate,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  bool operator ==(Object other) => other is TransactionModel && other.id == id;

  @override
  int get hashCode => id.hashCode;
}
