import 'package:flutter_test/flutter_test.dart';
import 'package:hesabaty/models/transaction_model.dart';
import 'package:hesabaty/models/wallet_model.dart';
import 'package:hesabaty/services/voice_parser_service.dart';

void main() {
  group('EgyptianVoiceParser v1.1.0', () {
    test('separates regular others spending from dedicated lending (سلف) and charity',
        () {
      const sentence =
          'جبت حاجات من السوبر ماركت ب 70 جنيه وجبت حاجة لحد ب 50 واديت واحد غلبان في الشارع 20';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 3);

      expect(drafts[0].amount, 70);
      expect(drafts[0].expenseType, ExpenseType.personal);
      expect(drafts[0].isCollection, isFalse);
      expect(drafts[0].title, contains('سوبر ماركت'));

      // "جبت حاجة لحد ب 50" maps cleanly to others (NOT loan)
      expect(drafts[1].amount, 50);
      expect(drafts[1].expenseType, ExpenseType.others);
      expect(drafts[1].isCollection, isFalse);

      expect(drafts[2].amount, 20);
      expect(drafts[2].expenseType, ExpenseType.charity);
      expect(drafts[2].title, 'مساعدة');
    });

    test('parses lending phrases (سلفت / سلف لـ) into ExpenseType.loan with personName',
        () {
      const sentence =
          'سلفت أحمد 500 جنيه وسلف لمحمد 200 انستاباي';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 2);

      expect(drafts[0].expenseType, ExpenseType.loan);
      expect(drafts[0].personName, 'أحمد');
      expect(drafts[0].amount, 500);
      expect(drafts[0].isCollection, isFalse);

      expect(drafts[1].expenseType, ExpenseType.loan);
      expect(drafts[1].personName, 'محمد');
      expect(drafts[1].amount, 200);
      expect(drafts[1].walletType, WalletType.instapay);
      expect(drafts[1].isCollection, isFalse);
    });

    test('parses debt collection phrases (تحصيل من / رجعلي) as isCollection',
        () {
      const sentence =
          'تحصيل من أحمد 200 جنيه وأحمد رجعلي 300 فودافون كاش';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 2);

      expect(drafts[0].isCollection, isTrue);
      expect(drafts[0].personName, 'أحمد');
      expect(drafts[0].amount, 200);
      expect(drafts[0].walletType, WalletType.cash);

      expect(drafts[1].isCollection, isTrue);
      expect(drafts[1].personName, 'أحمد');
      expect(drafts[1].amount, 300);
      expect(drafts[1].walletType, WalletType.vodafoneCash);
    });

    test('converts Eastern Arabic digits and written Egyptian numbers', () {
      const sentence =
          'اشتريت قهوة ب ٥٠ جنيه، وسلفت كريم مية وخمسين جنيه انستاباي، وصدقة لله ميتين';

      final drafts = EgyptianVoiceParser.parse(sentence);

      expect(drafts.length, 3);

      expect(drafts[0].amount, 50);
      expect(drafts[0].expenseType, ExpenseType.personal);

      expect(drafts[1].amount, 150);
      expect(drafts[1].expenseType, ExpenseType.loan);
      expect(drafts[1].personName, 'كريم');
      expect(drafts[1].walletType, WalletType.instapay);

      expect(drafts[2].amount, 200);
      expect(drafts[2].expenseType, ExpenseType.charity);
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

    test('maps non-lending عشان / بتاع / لأحمد to ExpenseType.others without creating a loan',
        () {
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
