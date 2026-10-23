import 'package:flutter_test/flutter_test.dart';
import 'package:maak/src/features/subscriptions/application/owner_finance_providers.dart';
import 'package:maak/src/features/wallet/data/wallet_repository.dart';
import 'package:maak/src/features/wallet/application/wallet_providers.dart';
import 'package:maak/src/features/wallet/domain/wallet_transaction.dart';

OwnerFinance _fin({
  double debt = 0,
  String rule = 'monthly',
  double threshold = 500,
  DateTime? last,
}) => OwnerFinance(
  sales: 0,
  rate: 0.1,
  commission: debt,
  collected: 0,
  debt: debt,
  rule: rule,
  threshold: threshold,
  lastSettlementAt: last,
);

void main() {
  group('مستحقات المحطة', () {
    test('نسبة المديونية من حد التسوية', () {
      expect(_fin(debt: 250).progress, 0.5);
      expect(_fin(debt: 900).progress, 1);
      expect(_fin(debt: 10, threshold: 0).progress, 0);
    });

    test('موعد التسوية القادمة حسب القاعدة', () {
      final now = DateTime(2026, 10, 23);
      expect(_fin().nextSettlement(now), DateTime(2026, 10, 31));
      expect(
        _fin(rule: 'cycle10', last: DateTime(2026, 10, 20)).nextSettlement(now),
        DateTime(2026, 10, 30),
      );
      expect(_fin(rule: 'cycle10').nextSettlement(now), isNull);
      expect(_fin(rule: 'custom').nextSettlement(now), isNull);
    });
  });

  test('طلبات السحب المعلّقة فقط محجوزة من الرصيد', () {
    const reqs = [
      WalletRequest(
        id: '1',
        type: TxType.deposit,
        amount: 10,
        status: 'pending',
      ),
      WalletRequest(
        id: '2',
        type: TxType.withdraw,
        amount: 4,
        status: 'pending',
      ),
      WalletRequest(
        id: '3',
        type: TxType.withdraw,
        amount: 1,
        status: 'pending',
      ),
    ];
    expect(heldForWithdrawals(reqs), 5);
  });
}
