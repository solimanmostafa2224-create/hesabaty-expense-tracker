import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'wallet_model.dart';

/// Expense categories tailored for personal spending, IOU tracking, and charity.
enum ExpenseType {
  personal,
  others,
  charity,
}

extension ExpenseTypeX on ExpenseType {
  String get arabicName {
    switch (this) {
      case ExpenseType.personal:
        return 'مصروف شخصي';
      case ExpenseType.others:
        return 'لشخص آخر';
      case ExpenseType.charity:
        return 'صدقة / مساعدة';
    }
  }

  String get shortName {
    switch (this) {
      case ExpenseType.personal:
        return 'شخصي';
      case ExpenseType.others:
        return 'لشخص آخر';
      case ExpenseType.charity:
        return 'صدقة';
    }
  }

  Color get color {
    switch (this) {
      case ExpenseType.personal:
        return AppColors.rose;
      case ExpenseType.others:
        return AppColors.sky;
      case ExpenseType.charity:
        return AppColors.amber;
    }
  }

  IconData get icon {
    switch (this) {
      case ExpenseType.personal:
        return Icons.shopping_bag_rounded;
      case ExpenseType.others:
        return Icons.people_alt_rounded;
      case ExpenseType.charity:
        return Icons.volunteer_activism_rounded;
    }
  }

  static ExpenseType fromKey(String? value) {
    for (final t in ExpenseType.values) {
      if (t.name == value) return t;
    }
    return ExpenseType.personal;
  }
}

/// Core expense transaction stored in Hive.
class TransactionModel {
  const TransactionModel({
    required this.id,
    required this.amount,
    required this.title,
    required this.walletType,
    required this.dateTime,
    required this.expenseType,
    this.personName,
    this.isSettled = false,
    this.settledAt,
    this.settledWalletType,
  });

  final String id;
  final double amount;
  final String title;
  final WalletType walletType;
  final DateTime dateTime;
  final ExpenseType expenseType;
  final String? personName;
  final bool isSettled;
  final DateTime? settledAt;
  final WalletType? settledWalletType;

  TransactionModel copyWith({
    String? id,
    double? amount,
    String? title,
    WalletType? walletType,
    DateTime? dateTime,
    ExpenseType? expenseType,
    String? personName,
    bool clearPersonName = false,
    bool? isSettled,
    DateTime? settledAt,
    WalletType? settledWalletType,
  }) {
    return TransactionModel(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      title: title ?? this.title,
      walletType: walletType ?? this.walletType,
      dateTime: dateTime ?? this.dateTime,
      expenseType: expenseType ?? this.expenseType,
      personName: clearPersonName ? null : (personName ?? this.personName),
      isSettled: isSettled ?? this.isSettled,
      settledAt: settledAt ?? this.settledAt,
      settledWalletType: settledWalletType ?? this.settledWalletType,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'amount': amount,
      'title': title,
      'walletType': walletType.name,
      'dateTime': dateTime.toIso8601String(),
      'expenseType': expenseType.name,
      'personName': personName,
      'isSettled': isSettled,
      'settledAt': settledAt?.toIso8601String(),
      'settledWalletType': settledWalletType?.name,
    };
  }

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    final settledWalletKey = json['settledWalletType'] as String?;
    return TransactionModel(
      id: json['id'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      title: json['title'] as String? ?? '',
      walletType: WalletTypeX.fromKey(json['walletType'] as String?),
      dateTime: DateTime.tryParse(json['dateTime'] as String? ?? '') ??
          DateTime.now(),
      expenseType: ExpenseTypeX.fromKey(json['expenseType'] as String?),
      personName: json['personName'] as String?,
      isSettled: json['isSettled'] as bool? ?? false,
      settledAt: json['settledAt'] != null
          ? DateTime.tryParse(json['settledAt'] as String)
          : null,
      settledWalletType: settledWalletKey != null
          ? WalletTypeX.fromKey(settledWalletKey)
          : null,
    );
  }
}

class ExpenseTypeAdapter extends TypeAdapter<ExpenseType> {
  @override
  final int typeId = 2;

  @override
  ExpenseType read(BinaryReader reader) {
    final index = reader.readByte();
    if (index >= 0 && index < ExpenseType.values.length) {
      return ExpenseType.values[index];
    }
    return ExpenseType.personal;
  }

  @override
  void write(BinaryWriter writer, ExpenseType obj) {
    writer.writeByte(obj.index);
  }
}

class TransactionModelAdapter extends TypeAdapter<TransactionModel> {
  @override
  final int typeId = 3;

  @override
  TransactionModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return TransactionModel(
      id: fields[0] as String? ?? '',
      amount: (fields[1] as num?)?.toDouble() ?? 0.0,
      title: fields[2] as String? ?? '',
      walletType: fields[3] as WalletType? ?? WalletType.cash,
      dateTime: fields[4] as DateTime? ?? DateTime.now(),
      expenseType: fields[5] as ExpenseType? ?? ExpenseType.personal,
      personName: fields[6] as String?,
      isSettled: fields[7] as bool? ?? false,
      settledAt: fields[8] as DateTime?,
      settledWalletType: fields[9] as WalletType?,
    );
  }

  @override
  void write(BinaryWriter writer, TransactionModel obj) {
    writer
      ..writeByte(10)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.amount)
      ..writeByte(2)
      ..write(obj.title)
      ..writeByte(3)
      ..write(obj.walletType)
      ..writeByte(4)
      ..write(obj.dateTime)
      ..writeByte(5)
      ..write(obj.expenseType)
      ..writeByte(6)
      ..write(obj.personName)
      ..writeByte(7)
      ..write(obj.isSettled)
      ..writeByte(8)
      ..write(obj.settledAt)
      ..writeByte(9)
      ..write(obj.settledWalletType);
  }
}
