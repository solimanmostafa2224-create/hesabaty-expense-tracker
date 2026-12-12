import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';

/// The three supported Egyptian payment wallets.
enum WalletType {
  cash,
  instapay,
  vodafoneCash,
}

extension WalletTypeX on WalletType {
  String get key => name;

  String get arabicName {
    switch (this) {
      case WalletType.cash:
        return 'كاش';
      case WalletType.instapay:
        return 'إنستاباي / بنك';
      case WalletType.vodafoneCash:
        return 'فودافون كاش';
    }
  }

  String get shortName {
    switch (this) {
      case WalletType.cash:
        return 'كاش';
      case WalletType.instapay:
        return 'إنستاباي';
      case WalletType.vodafoneCash:
        return 'فودافون كاش';
    }
  }

  IconData get icon {
    switch (this) {
      case WalletType.cash:
        return Icons.payments_rounded;
      case WalletType.instapay:
        return Icons.account_balance_rounded;
      case WalletType.vodafoneCash:
        return Icons.phone_android_rounded;
    }
  }

  Color get color {
    switch (this) {
      case WalletType.cash:
        return AppColors.emerald;
      case WalletType.instapay:
        return AppColors.sky;
      case WalletType.vodafoneCash:
        return AppColors.rose;
    }
  }

  static WalletType fromKey(String? value) {
    for (final t in WalletType.values) {
      if (t.name == value) return t;
    }
    return WalletType.cash;
  }
}

/// Persistent balance and added-funds total for a single wallet.
class WalletModel {
  const WalletModel({
    required this.type,
    required this.balance,
    required this.totalAdded,
    required this.updatedAt,
  });

  final WalletType type;
  final double balance;
  final double totalAdded;
  final DateTime updatedAt;

  WalletModel copyWith({
    WalletType? type,
    double? balance,
    double? totalAdded,
    DateTime? updatedAt,
  }) {
    return WalletModel(
      type: type ?? this.type,
      balance: balance ?? this.balance,
      totalAdded: totalAdded ?? this.totalAdded,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'type': type.name,
      'balance': balance,
      'totalAdded': totalAdded,
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory WalletModel.fromJson(Map<String, dynamic> json) {
    return WalletModel(
      type: WalletTypeX.fromKey(json['type'] as String?),
      balance: (json['balance'] as num?)?.toDouble() ?? 0.0,
      totalAdded: (json['totalAdded'] as num?)?.toDouble() ?? 0.0,
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

/// Record of funds added or topped up into a wallet.
class FundRecord {
  const FundRecord({
    required this.id,
    required this.walletType,
    required this.amount,
    required this.dateTime,
    this.note,
  });

  final String id;
  final WalletType walletType;
  final double amount;
  final DateTime dateTime;
  final String? note;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'walletType': walletType.name,
      'amount': amount,
      'dateTime': dateTime.toIso8601String(),
      'note': note,
    };
  }

  factory FundRecord.fromJson(Map<String, dynamic> json) {
    return FundRecord(
      id: json['id'] as String? ?? '',
      walletType: WalletTypeX.fromKey(json['walletType'] as String?),
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      dateTime: DateTime.tryParse(json['dateTime'] as String? ?? '') ??
          DateTime.now(),
      note: json['note'] as String?,
    );
  }
}

class WalletTypeAdapter extends TypeAdapter<WalletType> {
  @override
  final int typeId = 0;

  @override
  WalletType read(BinaryReader reader) {
    final index = reader.readByte();
    if (index >= 0 && index < WalletType.values.length) {
      return WalletType.values[index];
    }
    return WalletType.cash;
  }

  @override
  void write(BinaryWriter writer, WalletType obj) {
    writer.writeByte(obj.index);
  }
}

class WalletModelAdapter extends TypeAdapter<WalletModel> {
  @override
  final int typeId = 1;

  @override
  WalletModel read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return WalletModel(
      type: fields[0] as WalletType? ?? WalletType.cash,
      balance: (fields[1] as num?)?.toDouble() ?? 0.0,
      totalAdded: (fields[2] as num?)?.toDouble() ?? 0.0,
      updatedAt: fields[3] as DateTime? ?? DateTime.now(),
    );
  }

  @override
  void write(BinaryWriter writer, WalletModel obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.type)
      ..writeByte(1)
      ..write(obj.balance)
      ..writeByte(2)
      ..write(obj.totalAdded)
      ..writeByte(3)
      ..write(obj.updatedAt);
  }
}

class FundRecordAdapter extends TypeAdapter<FundRecord> {
  @override
  final int typeId = 4;

  @override
  FundRecord read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return FundRecord(
      id: fields[0] as String? ?? '',
      walletType: fields[1] as WalletType? ?? WalletType.cash,
      amount: (fields[2] as num?)?.toDouble() ?? 0.0,
      dateTime: fields[3] as DateTime? ?? DateTime.now(),
      note: fields[4] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, FundRecord obj) {
    writer
      ..writeByte(5)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.walletType)
      ..writeByte(2)
      ..write(obj.amount)
      ..writeByte(3)
      ..write(obj.dateTime)
      ..writeByte(4)
      ..write(obj.note);
  }
}
