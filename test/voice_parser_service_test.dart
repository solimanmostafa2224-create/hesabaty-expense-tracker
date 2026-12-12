import 'package:flutter_test/flutter_test.dart';
import 'package:hesabaty/models/transaction_model.dart';
import 'package:hesabaty/models/wallet_model.dart';
import 'package:hesabaty/services/voice_parser_service.dart';

void main() {
  group('EgyptianVoiceParser', () {
    test('parses exact multi-item prompt sentence into 3 typed items', () {
      const sentence =
          'جبت حاجات من السوبر ماركت ب 70 جنيه وجبت طلبات لأحمد ب 50 واديت واحد غلبان في الشارع 20';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 3);

      expect(drafts[0].amount, 70);
      expect(drafts[0].expenseType, ExpenseType.personal);
      expect(drafts[0].title, contains('سوبر ماركت'));
      expect(drafts[0].walletType, WalletType.cash);

      expect(drafts[1].amount, 50);
      expect(drafts[1].expenseType, ExpenseType.others);
      expect(drafts[1].personName, 'أحمد');
      expect(drafts[1].title, contains('طلبات'));

      expect(drafts[2].amount, 20);
      expect(drafts[2].expenseType, ExpenseType.charity);
      expect(drafts[2].title, 'مساعدة');
      expect(drafts[2].personName, isNull);
    });

    test('converts Eastern Arabic digits and written Egyptian numbers', () {
      const sentence =
          'اشتريت قهوة ب ٥٠ جنيه، وحولت لمحمد مية وخمسين جنيه انستاباي، وصدقة لله ميتين';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 3);

      expect(drafts[0].amount, 50);
      expect(drafts[0].expenseType, ExpenseType.personal);

      expect(drafts[1].amount, 150);
      expect(drafts[1].expenseType, ExpenseType.others);
      expect(drafts[1].personName, 'محمد');
      expect(drafts[1].walletType, WalletType.instapay);

      expect(drafts[2].amount, 200);
      expect(drafts[2].expenseType, ExpenseType.charity);
    });

    test('detects Vodafone Cash, InstaPay, and Cash wallets accurately', () {
      const sentence =
          'شحنت رصيد ب 100 فودافون كاش ودفعت فاتورة النت 300 انستاباي وجبت فطار ب 45 كاش';

      final drafts = EgyptianVoiceParser.parse(
        sentence,
        defaultWallet: WalletType.instapay,
      );

      expect(drafts.length, 3);
      expect(drafts[0].walletType, WalletType.vodafoneCash);
      expect(drafts[0].amount, 100);
      expect(drafts[1].walletType, WalletType.instapay);
      expect(drafts[1].amount, 300);
      expect(drafts[2].walletType, WalletType.cash);
      expect(drafts[2].amount, 45);
    });

    test('keeps non-person L-words like لبن and لحمة and للبيت as personal', () {
      const sentence =
          'جبت لبن ب 40 جنيه ولحمة ب 350 وجبت حاجات للبيت ب 200';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 3);
      for (final d in drafts) {
        expect(d.expenseType, ExpenseType.personal);
        expect(d.personName, isNull);
      }
    });

    test('detects عشان and بتاع and سلفة IOU cues', () {
      const sentence =
          'دفعت أوردر عشان كريم ب 120 ودفعت اشتراك بتاع سارة 85.5';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 2);
      expect(drafts[0].expenseType, ExpenseType.others);
      expect(drafts[0].personName, 'كريم');
      expect(drafts[0].amount, 120);

      expect(drafts[1].expenseType, ExpenseType.others);
      expect(drafts[1].personName, 'سارة');
      expect(drafts[1].amount, 85.5);
    });

    test('handles empty or non-numeric input gracefully', () {
      expect(EgyptianVoiceParser.parse('   '), isEmpty);
      expect(EgyptianVoiceParser.parse('جبت حاجات من السوبر ماركت'), isEmpty);
    });
  });
}
