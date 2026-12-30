import 'package:flutter/foundation.dart';
import '../../../core/data/safe_read.dart';

/// عملة التطبيق الموحّدة (الدينار الأردني).
const kCurrencySymbol = 'د.أ';

/// نوع وسيلة الدفع المحفوظة.
enum PaymentMethodKind {
  bank('bank'),
  card('card');

  const PaymentMethodKind(this.id);

  final String id;

  static PaymentMethodKind fromId(String? id) => values.firstWhere(
        (k) => k.id == id,
        orElse: () => PaymentMethodKind.card,
      );
}

/// وسيلة دفع محفوظة يعرضها العميل في محفظته.
@immutable
class SavedPaymentMethod {
  const SavedPaymentMethod({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.kind,
    this.isDefault = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final PaymentMethodKind kind;
  final bool isDefault;

  Map<String, dynamic> toMap() => {
        'title': title,
        'subtitle': subtitle,
        'kind': kind.id,
        'isDefault': isDefault,
      };

  factory SavedPaymentMethod.fromMap(String id, Map<String, dynamic> map) =>
      SavedPaymentMethod(
        id: id,
        title: readAs<String>(map['title']) ?? '',
        subtitle: readAs<String>(map['subtitle']) ?? '',
        kind: PaymentMethodKind.fromId(readAs<String>(map['kind'])),
        isDefault: readAs<bool>(map['isDefault']) ?? false,
      );
}

/// اشتراك العميل في إحدى باقات المنصّة.
@immutable
class Subscription {
  const Subscription({
    required this.planName,
    required this.monthlyPrice,
    required this.expiresAt,
    this.autoRenew = true,
  });

  final String planName;
  final double monthlyPrice;
  final DateTime? expiresAt;
  final bool autoRenew;

  /// عدد الأيام المتبقية حتى انتهاء الاشتراك، بدلالة الوقت الحالي.
  int get daysRemaining {
    if (expiresAt == null) return 0;
    final diff = expiresAt!.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  bool get isActive => expiresAt != null && expiresAt!.isAfter(DateTime.now());

  Map<String, dynamic> toMap() => {
        'planName': planName,
        'monthlyPrice': monthlyPrice,
        if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
        'autoRenew': autoRenew,
      };

  factory Subscription.fromMap(Map<String, dynamic> map) => Subscription(
        planName: readAs<String>(map['planName']) ?? '',
        monthlyPrice: readNum(map['monthlyPrice'])?.toDouble() ?? 0,
        expiresAt: DateTime.tryParse(readAs<String>(map['expiresAt']) ?? ''),
        autoRenew: readAs<bool>(map['autoRenew']) ?? true,
      );
}

/// العمولات والمستحقات على العميل تجاه المنصّة.
@immutable
class Dues {
  const Dues({
    this.currentDebt = 0,
    this.suspensionLimit = 0,
    this.nextSettlementAt,
  });

  final double currentDebt;

  /// الحد الذي يتوقّف عنده الحساب مؤقتاً إذا بلغته المديونية.
  final double suspensionLimit;
  final DateTime? nextSettlementAt;

  double get progress =>
      suspensionLimit <= 0 ? 0 : (currentDebt / suspensionLimit).clamp(0, 1);

  Map<String, dynamic> toMap() => {
        'currentDebt': currentDebt,
        'suspensionLimit': suspensionLimit,
        if (nextSettlementAt != null)
          'nextSettlementAt': nextSettlementAt!.toIso8601String(),
      };

  factory Dues.fromMap(Map<String, dynamic> map) => Dues(
        currentDebt: readNum(map['currentDebt'])?.toDouble() ?? 0,
        suspensionLimit: readNum(map['suspensionLimit'])?.toDouble() ?? 0,
        nextSettlementAt:
            DateTime.tryParse(readAs<String>(map['nextSettlementAt']) ?? ''),
      );
}

/// كامل بيانات محفظة العميل — وثيقة واحدة في Firestore ليصل التحديث لحظياً.
@immutable
class WalletAccount {
  const WalletAccount({
    required this.publicId,
    required this.balance,
    required this.pendingBalance,
    required this.lastTransactionAmount,
    this.subscription,
    this.dues = const Dues(),
    this.paymentMethods = const [],
  });

  /// المعرّف المعروض للعميل (مثل 4421-8890).
  final String publicId;
  final double balance;
  final double pendingBalance;

  /// قيمة آخر عملية (موجبة إيداع، سالبة سحب).
  final double lastTransactionAmount;
  final Subscription? subscription;
  final Dues dues;
  final List<SavedPaymentMethod> paymentMethods;

  WalletAccount copyWith({
    double? balance,
    double? pendingBalance,
    double? lastTransactionAmount,
  }) {
    return WalletAccount(
      publicId: publicId,
      balance: balance ?? this.balance,
      pendingBalance: pendingBalance ?? this.pendingBalance,
      lastTransactionAmount:
          lastTransactionAmount ?? this.lastTransactionAmount,
      subscription: subscription,
      dues: dues,
      paymentMethods: paymentMethods,
    );
  }

  Map<String, dynamic> toMap() => {
        'publicId': publicId,
        'balance': balance,
        'pendingBalance': pendingBalance,
        'lastTransactionAmount': lastTransactionAmount,
        if (subscription != null) 'subscription': subscription!.toMap(),
        'dues': dues.toMap(),
        'paymentMethods': paymentMethods.map((m) => m.toMap()).toList(),
      };

  factory WalletAccount.fromMap(String id, Map<String, dynamic> map) {
    final rawSub = readMap(map['subscription']);
    final rawDues = readMap(map['dues']);
    final rawMethods = readMaps(map['paymentMethods']);

    return WalletAccount(
      publicId: readAs<String>(map['publicId']) ?? id,
      balance: readNum(map['balance'])?.toDouble() ?? 0,
      pendingBalance: readNum(map['pendingBalance'])?.toDouble() ?? 0,
      lastTransactionAmount:
          readNum(map['lastTransactionAmount'])?.toDouble() ?? 0,
      subscription: rawSub == null ? null : Subscription.fromMap(rawSub),
      dues: rawDues == null ? const Dues() : Dues.fromMap(rawDues),
      paymentMethods: [
        for (var i = 0; i < rawMethods.length; i++)
          SavedPaymentMethod.fromMap(
            '$i',
            rawMethods[i],
          ),
      ],
    );
  }
}
