import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../models/transaction_model.dart';
import '../models/wallet_model.dart';

/// Editable draft produced by [EgyptianVoiceParser] before user confirmation.
class ParsedExpenseDraft {
  const ParsedExpenseDraft({
    required this.amount,
    required this.title,
    required this.walletType,
    required this.expenseType,
    this.personName,
    this.isCollection = false,
    this.rawClause = '',
  });

  final double amount;
  final String title;
  final WalletType walletType;
  final ExpenseType expenseType;
  final String? personName;
  final bool isCollection;
  final String rawClause;

  ParsedExpenseDraft copyWith({
    double? amount,
    String? title,
    WalletType? walletType,
    ExpenseType? expenseType,
    String? personName,
    bool clearPersonName = false,
    bool? isCollection,
    String? rawClause,
  }) {
    return ParsedExpenseDraft(
      amount: amount ?? this.amount,
      title: title ?? this.title,
      walletType: walletType ?? this.walletType,
      expenseType: expenseType ?? this.expenseType,
      personName: clearPersonName ? null : (personName ?? this.personName),
      isCollection: isCollection ?? this.isCollection,
      rawClause: rawClause ?? this.rawClause,
    );
  }
}

/// Rule-based NLP/Regex parser tailored for Egyptian Arabic spoken expenses,
/// lending (`سلف`), and collections (`تحصيل`).
class EgyptianVoiceParser {
  EgyptianVoiceParser._();

  static const List<String> _spendingVerbs = <String>[
    'جبت',
    'اشتريت',
    'دفعت',
    'اديت',
    'أديت',
    'صرفت',
    'حولت',
    'بعت',
    'طلعت',
    'خدت',
    'حاسبت',
    'سحبت',
    'سلفت',
    'سلف',
    'سلفة',
    'تحصيل',
    'حصلت',
    'استلمت',
    'قبضت',
    'رجعلي',
    'رجعتلي',
    'سددلي',
    'كلفني',
    'اتغديت',
    'فطرت',
    'اتعشيت',
    'ركبت',
    'شحنت',
  ];

  static const List<String> _charityKeywords = <String>[
    'غلبان',
    'غلابة',
    'غلابه',
    'فقير',
    'محتاج',
    'مسكين',
    'صدقة',
    'صدقه',
    'زكاة',
    'زكاه',
    'لله',
    'في سبيل الله',
    'مساعدة',
    'مساعده',
    'تبرع',
    'تبرعات',
    'يتيم',
    'شحات',
    'رسالة',
    'رساله',
    'الأورمان',
    'الاورمان',
    '57357',
    'مصر الخير',
  ];

  /// Words starting with "ل" that are items/places rather than people.
  static const Set<String> _nonPersonLWords = <String>{
    'لبن',
    'لحمة',
    'لحمه',
    'لحم',
    'ليمون',
    'لب',
    'لوز',
    'لابتوب',
    'لعب',
    'لعبة',
    'لعبه',
    'لمبة',
    'لمبه',
    'لوازم',
    'لبس',
    'لحد',
    'لشخص',
    'لغيري',
    'للسوبر',
    'للبيت',
    'للشغل',
    'للنت',
    'للعربية',
    'للعربيه',
    'للكهرباء',
    'للكهربا',
    'للغاز',
    'للمياه',
    'للمية',
    'للميه',
    'للشقة',
    'للشقه',
    'للإيجار',
    'للايجار',
    'للمواصلات',
    'للمدرسة',
    'للمدرسه',
    'للأكل',
    'للاكل',
    'للمحل',
    'للمطبخ',
    'للشارع',
    'لله',
    'للمسجد',
    'للجامع',
    'للفقراء',
    'للغلابة',
    'للغلبان',
    'للصدقة',
    'للزكاة',
    'ليوم',
    'ليا',
    'لي',
    'ليه',
    'لينا',
    'لهم',
  };

  static const Map<String, int> _writtenUnits = <String, int>{
    'واحد': 1,
    'اتنين': 2,
    'اثنين': 2,
    'تلاتة': 3,
    'تلاته': 3,
    'ثلاثة': 3,
    'أربعة': 4,
    'اربعة': 4,
    'اربعه': 4,
    'خمسة': 5,
    'خمسه': 5,
    'ستة': 6,
    'سته': 6,
    'سبعة': 7,
    'سبعه': 7,
    'تمانية': 8,
    'تمانيه': 8,
    'ثمانية': 8,
    'تسعة': 9,
    'تسعه': 9,
  };

  static const Map<String, int> _writtenTens = <String, int>{
    'عشرة': 10,
    'عشره': 10,
    'حداشر': 11,
    'اتناشر': 12,
    'تلتاشر': 13,
    'اربعتاشر': 14,
    'خمستاشر': 15,
    'ستاشر': 16,
    'سبعتاشر': 17,
    'تمنتاشر': 18,
    'تسعتاشر': 19,
    'عشرين': 20,
    'تلاتين': 30,
    'ثلاثين': 30,
    'أربعين': 40,
    'اربعين': 40,
    'خمسين': 50,
    'ستين': 60,
    'سبعين': 70,
    'تمانين': 80,
    'ثمانين': 80,
    'تسعين': 90,
  };

  static const Map<String, int> _writtenHundreds = <String, int>{
    'مية': 100,
    'ميه': 100,
    'مائة': 100,
    'ميتين': 200,
    'متين': 200,
    'تلتمية': 300,
    'تلتميه': 300,
    'ثلاثمائة': 300,
    'ربعمية': 400,
    'ربعميه': 400,
    'خمسمية': 500,
    'خمسميه': 500,
    'ستمية': 600,
    'ستميه': 600,
    'سبعمية': 700,
    'سبعميه': 700,
    'تمنمية': 800,
    'تمنميه': 800,
    'تسعمية': 900,
    'تسعميه': 900,
  };

  static const Map<String, int> _writtenThousands = <String, int>{
    'ألف': 1000,
    'الف': 1000,
    'ألفين': 2000,
    'الفين': 2000,
    'تلات تلاف': 3000,
    'اربع تلاف': 4000,
    'خمس تلاف': 5000,
  };

  /// Parses an Egyptian Arabic sentence into one or more [ParsedExpenseDraft] items.
  static List<ParsedExpenseDraft> parse(
    String input, {
    WalletType defaultWallet = WalletType.cash,
  }) {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const <ParsedExpenseDraft>[];

    var normalized = _normalizeDigits(trimmed);
    normalized = _normalizeWrittenNumbers(normalized);

    final clauses = _splitIntoClauses(normalized);
    final drafts = <ParsedExpenseDraft>[];

    for (final clause in clauses) {
      final draft = _parseSingleClause(clause, defaultWallet: defaultWallet);
      if (draft != null) {
        drafts.add(draft);
      }
    }
    return drafts;
  }

  static String _normalizeDigits(String text) {
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const western = '0123456789';
    final buffer = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      final idx = eastern.indexOf(ch);
      if (idx != -1) {
        buffer.write(western[idx]);
      } else {
        buffer.write(ch);
      }
    }
    return buffer.toString();
  }

  /// Replaces Egyptian spoken number phrases (including compound forms like
  /// "مية وخمسين" -> "150", "ألف ونص" -> "1500") with Western digits.
  static String _normalizeWrittenNumbers(String text) {
    var result = text.replaceAll(RegExp(r'\s+'), ' ');

    // Handle "ألف ونص" / "الف وربع"
    result = result.replaceAllMapped(
      RegExp(r'(?:^|\s)(ألف|الف)\s+و(نص|نصف)(?=\s|$)'),
      (m) => ' 1500',
    );
    result = result.replaceAllMapped(
      RegExp(r'(?:^|\s)(ألف|الف)\s+وربع(?=\s|$)'),
      (m) => ' 1250',
    );
    result = result.replaceAllMapped(
      RegExp(r'(?:^|\s)(مية|ميه|مائة)\s+و(نص|نصف)(?=\s|$)'),
      (m) => ' 150',
    );

    // Handle multi-word thousands like "تلات تلاف"
    for (final entry in _writtenThousands.entries) {
      if (entry.key.contains(' ')) {
        result = result.replaceAll(
          RegExp('(?:^|\\s)${RegExp.escape(entry.key)}(?=\\s|\$)'),
          ' ${entry.value}',
        );
      }
    }

    // Token-level compound number evaluation: e.g. "ألف و خمسمية و خمسين"
    final tokens = result.split(' ');
    final out = <String>[];
    var i = 0;

    while (i < tokens.length) {
      final t = tokens[i];
      final stripped = t.startsWith('ب') && t.length > 2 ? t.substring(1) : null;
      final firstVal = _singleWordNumber(t) ??
          (stripped != null ? _singleWordNumber(stripped) : null);

      // Avoid converting "واحد" in non-numeric phrases like "واحد غلبان" or "واحد صاحبي".
      if (firstVal == 1 && !_isNumericOneContext(tokens, i)) {
        out.add(t);
        i++;
        continue;
      }

      if (firstVal == null) {
        out.add(t);
        i++;
        continue;
      }

      final prefix =
          (stripped != null && _singleWordNumber(t) == null) ? 'ب' : '';
      var total = firstVal;
      var j = i + 1;

      while (j < tokens.length) {
        final next = tokens[j];
        var nextWord = next;
        if (nextWord == 'و' && j + 1 < tokens.length) {
          final afterWaw = _singleWordNumber(tokens[j + 1]);
          if (afterWaw != null && _canCombine(total, afterWaw)) {
            total += afterWaw;
            j += 2;
            continue;
          }
          break;
        }
        if (nextWord.startsWith('و') && nextWord.length > 1) {
          nextWord = nextWord.substring(1);
          final val = _singleWordNumber(nextWord);
          if (val != null && _canCombine(total, val)) {
            total += val;
            j++;
            continue;
          }
        }
        break;
      }

      out.add('$prefix$total');
      i = j;
    }

    return out.join(' ').trim();
  }

  static bool _isNumericOneContext(List<String> tokens, int index) {
    if (index + 1 >= tokens.length) return false;
    final next = tokens[index + 1];
    if (next == 'جنيه' || next == 'جنية' || next == 'ج.م') return true;
    if (next == 'و' && index + 2 < tokens.length) {
      final afterWaw = _singleWordNumber(tokens[index + 2]);
      if (afterWaw != null && afterWaw >= 20 && afterWaw < 100) return true;
    }
    if (next.startsWith('و') && next.length > 1) {
      final afterWaw = _singleWordNumber(next.substring(1));
      if (afterWaw != null && afterWaw >= 20 && afterWaw < 100) return true;
    }
    return false;
  }

  static bool _canCombine(int currentTotal, int nextPart) {
    if (currentTotal >= 1000 && nextPart < 1000) return true;
    if (currentTotal >= 100 && (currentTotal % 100 == 0) && nextPart < 100) {
      return true;
    }
    if (currentTotal >= 20 &&
        currentTotal < 100 &&
        (currentTotal % 10 == 0) &&
        nextPart > 0 &&
        nextPart < 10) {
      return true;
    }
    return false;
  }

  static int? _singleWordNumber(String word) {
    return _writtenThousands[word] ??
        _writtenHundreds[word] ??
        _writtenTens[word] ??
        _writtenUnits[word];
  }

  static List<String> _splitIntoClauses(String text) {
    // 1. Replace punctuation & explicit multi-item connectors with a separator
    // while preserving decimal points inside numbers like 85.5.
    var s = text
        .replaceAll(RegExp(r'(?:[،,؛;\n]|(?<!\d)\.(?!\d))+'), ' | ')
        .replaceAll(RegExp(r'\s+(?:وبعدين|وكمان|بعدها|كمان)\s+'), ' | ');

    // 2. Split on `و` before "<Person> رجعلي/سددلي/استلف"
    s = s.replaceAllMapped(
      RegExp(
        r'\s+و\s*([\u0621-\u064A]+\s+(?:رجعلي|رجع\s+لي|رجعتلي|سددلي|استلف|دفعلي))(?=\s|$)',
      ),
      (m) => ' | ${m.group(1)}',
    );

    // 3. Split on `و` before known Egyptian spending/lending/collection verbs.
    final verbsAlternation = _spendingVerbs.map(RegExp.escape).join('|');
    s = s.replaceAllMapped(
      RegExp('\\s+و\\s*($verbsAlternation)(?=\\s)'),
      (m) => ' | ${m.group(1)}',
    );

    // 4. Split on `و` followed by `بـ? <number>` or `<number> جنيه`.
    s = s.replaceAllMapped(
      RegExp(r'\s+و\s*(بـ?\s*\d+|\d+\s*(?:جنيه|جنية|ج\.م))'),
      (m) => ' | ${m.group(1)}',
    );

    final initialParts = s
        .split('|')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    // 5. If a single clause still contains multiple separate prices, split after each price unit.
    final result = <String>[];
    final priceBoundary = RegExp(
      r'(?:بـ?\s*\d+(?:\.\d+)?\s*(?:جنيه|جنية|ج\.م|ج(?=\s|$))?|\d+(?:\.\d+)?\s*(?:جنيه|جنية|ج\.م))',
    );

    for (final part in initialParts) {
      final matches = priceBoundary.allMatches(part).toList();
      if (matches.length <= 1) {
        result.add(part);
        continue;
      }

      var start = 0;
      for (var k = 0; k < matches.length; k++) {
        final end = matches[k].end;
        final sub = part.substring(start, end).trim();
        if (sub.isNotEmpty) result.add(sub);
        start = end;
      }
      if (start < part.length) {
        final tail = part.substring(start).trim();
        if (tail.isNotEmpty && result.isNotEmpty) {
          result[result.length - 1] = '${result.last} $tail';
        }
      }
    }

    return result;
  }

  static ParsedExpenseDraft? _parseSingleClause(
    String clause, {
    required WalletType defaultWallet,
  }) {
    final amountInfo = _extractAmount(clause);
    if (amountInfo == null || amountInfo.amount <= 0) return null;

    final wallet = _detectWallet(clause) ?? defaultWallet;
    final classification = _classifyClause(clause);
    final title = _cleanTitle(
      clause,
      amountMatch: amountInfo.matchedText,
      expenseType: classification.type,
      personName: classification.personName,
      isCollection: classification.isCollection,
    );

    return ParsedExpenseDraft(
      amount: amountInfo.amount,
      title: title,
      walletType: wallet,
      expenseType: classification.type,
      personName: classification.personName,
      isCollection: classification.isCollection,
      rawClause: clause,
    );
  }

  static _AmountMatch? _extractAmount(String clause) {
    // Priority 1: Explicit "ب 70" or "بـ70 جنيه"
    final explicitPrice = RegExp(
      r'بـ?\s*(\d+(?:\.\d+)?)\s*(?:جنيه|جنية|ج\.م|ج(?=\s|$))?',
    ).firstMatch(clause);
    if (explicitPrice != null) {
      final val = double.tryParse(explicitPrice.group(1)!);
      if (val != null) {
        return _AmountMatch(val, explicitPrice.group(0)!);
      }
    }

    // Priority 2: "<number> جنيه / ج.م / ج"
    final currencyMatch = RegExp(
      r'(\d+(?:\.\d+)?)\s*(?:جنيه|جنية|ج\.م|ج(?=\s|$))',
    ).firstMatch(clause);
    if (currencyMatch != null) {
      final val = double.tryParse(currencyMatch.group(1)!);
      if (val != null) {
        return _AmountMatch(val, currencyMatch.group(0)!);
      }
    }

    // Priority 3: Fallback numeric token (skipping known org numbers like 57357 if another number exists)
    final allNumbers =
        RegExp(r'(?<!\d)(\d+(?:\.\d+)?)(?!\d)').allMatches(clause).toList();
    if (allNumbers.isEmpty) return null;

    for (final m in allNumbers.reversed) {
      if (m.group(1) == '57357' && allNumbers.length > 1) continue;
      final val = double.tryParse(m.group(1)!);
      if (val != null) {
        return _AmountMatch(val, m.group(0)!);
      }
    }
    return null;
  }

  static WalletType? _detectWallet(String clause) {
    if (RegExp(
      r'إنستاباي|انستاباي|إنستا باي|انستا باي|instapay|بنك|فيزا|كارت|تحويل بنكي',
      caseSensitive: false,
    ).hasMatch(clause)) {
      return WalletType.instapay;
    }
    if (RegExp(
      r'فودافون|فودافون كاش|محفظة|محفظه|vodafone',
      caseSensitive: false,
    ).hasMatch(clause)) {
      return WalletType.vodafoneCash;
    }
    if (RegExp(r'كاش|نقدي|نقدا').hasMatch(clause)) {
      return WalletType.cash;
    }
    return null;
  }

  static _Classification _classifyClause(String clause) {
    // 1. Collection check ("تحصيل من أحمد 200", "أحمد رجعلي 200", "استلمت من سارة 150")
    final collectionFromMatch = RegExp(
      r'(?:تحصيل|حصلت|استلمت|قبضت)\s+(?:من\s+)?([\u0621-\u064A]+)',
    ).firstMatch(clause);
    if (collectionFromMatch != null) {
      final candidate = collectionFromMatch.group(1)!;
      if (!_isBlockedPersonWord(candidate)) {
        return _Classification(
          ExpenseType.loan,
          candidate,
          isCollection: true,
        );
      }
    }

    final returnedByPersonMatch = RegExp(
      r'([\u0621-\u064A]+)\s+(?:رجعلي|رجع\s+لي|رجعتلي|سددلي|سدد|اداني|أداني|دفعلي)(?=\s|$)',
    ).firstMatch(clause);
    if (returnedByPersonMatch != null) {
      final candidate = returnedByPersonMatch.group(1)!;
      if (!_isBlockedPersonWord(candidate)) {
        return _Classification(
          ExpenseType.loan,
          candidate,
          isCollection: true,
        );
      }
    }

    if (RegExp(r'(?:^|\s)(?:تحصيل|رجعلي|رجعتلي|سددلي)(?=\s|$)')
        .hasMatch(clause)) {
      final afterKeyword = RegExp(
        r'(?:تحصيل|رجعلي|رجعتلي|سددلي)\s+(?:من\s+)?([\u0621-\u064A]+)',
      ).firstMatch(clause);
      final person = afterKeyword != null &&
              !_isBlockedPersonWord(afterKeyword.group(1)!)
          ? afterKeyword.group(1)!
          : null;
      return _Classification(ExpenseType.loan, person, isCollection: true);
    }

    // 2. Charity check ("اديت واحد غلبان..." is Charity).
    for (final kw in _charityKeywords) {
      if (clause.contains(kw)) {
        return const _Classification(ExpenseType.charity, null);
      }
    }

    // 3. Dedicated Lending Scope (`سلف`): "سلفت أحمد 500" / "سلف لمحمد 200"
    final lentToMatch = RegExp(
      r'(?:سلفت|سلف|سلفة|سلفه|قرض|دين)\s+(?:لـ?\s*)?([\u0621-\u064A]+)',
    ).firstMatch(clause);
    if (lentToMatch != null) {
      var candidate = lentToMatch.group(1)!;
      if (candidate.startsWith('ل') &&
          candidate.length >= 3 &&
          !_nonPersonLWords.contains(candidate) &&
          !candidate.startsWith('لل')) {
        candidate = candidate.substring(1);
      }
      if (!_isBlockedPersonWord(candidate)) {
        return _Classification(ExpenseType.loan, candidate);
      }
    }

    final borrowedMatch = RegExp(
      r'([\u0621-\u064A]+)\s+(?:استلف|اخد\s+سلف|أخد\s+سلف)(?=\s|$)',
    ).firstMatch(clause);
    if (borrowedMatch != null) {
      final candidate = borrowedMatch.group(1)!;
      if (!_isBlockedPersonWord(candidate)) {
        return _Classification(ExpenseType.loan, candidate);
      }
    }

    if (RegExp(r'(?:^|\s)(?:سلفت|سلف|سلفة|سلفه|قرض)(?=\s|$)').hasMatch(clause)) {
      return const _Classification(ExpenseType.loan, null);
    }

    // 4. Other / Misc Spending Scope (`لشخص آخر / غرض آخر` - NO debt created):
    // e.g. "جبت حاجة لحد ب 50", "جبت طلبات لأحمد ب 50", "أوردر عشان كريم"
    if (RegExp(r'(?:^|\s)(?:لحد|لشخص|لغيري|غرض\s+آخر|غرض\s+تاني)(?=\s|$)')
        .hasMatch(clause)) {
      return const _Classification(ExpenseType.others, null);
    }

    final explicitOtherPersonRegex = RegExp(
      r'(?:عشان|علشان|بتاع|بتاعة|بتوع|لحساب|بدل|مكان)\s+([\u0621-\u064A]+)',
    );
    final explicitOtherMatch = explicitOtherPersonRegex.firstMatch(clause);
    if (explicitOtherMatch != null) {
      final candidate = explicitOtherMatch.group(1)!;
      if (!_isBlockedPersonWord(candidate)) {
        return _Classification(ExpenseType.others, candidate);
      }
    }

    // Prefix "لـ" / "ل" attached to a person's name without lending keywords -> ExpenseType.others
    final tokens = clause.split(RegExp(r'\s+'));
    for (final rawToken in tokens) {
      final token = rawToken.replaceAll(RegExp(r'[^\u0621-\u064A]'), '');
      if (token.length < 3) continue;
      if (_nonPersonLWords.contains(token)) continue;
      if (token.startsWith('لل')) continue;

      if (token.startsWith('ل')) {
        final name = token.substring(1);
        if (name.length >= 2 && !_isBlockedPersonWord(name)) {
          return _Classification(ExpenseType.others, name);
        }
      }
    }

    return const _Classification(ExpenseType.personal, null);
  }

  static bool _isBlockedPersonWord(String word) {
    if (_nonPersonLWords.contains(word) || _nonPersonLWords.contains('ل$word')) {
      return true;
    }
    const stopWords = <String>{
      'واحد',
      'حد',
      'نفس',
      'نفسي',
      'البيت',
      'الشغل',
      'العربية',
      'العربيه',
      'الشقة',
      'الشقه',
      'المحل',
      'السوبر',
      'الماركت',
      'الشارع',
      'الكل',
      'العيال',
      'غلبان',
      'فقير',
      'محتاج',
      'جنيه',
      'جنية',
      'كاش',
      'فودافون',
      'انستاباي',
      'إنستاباي',
      'من',
      'فلوس',
      'الفلوس',
      'سلف',
      'سلفة',
      'سلفه',
    };
    return stopWords.contains(word);
  }

  static String _cleanTitle(
    String clause, {
    required String amountMatch,
    required ExpenseType expenseType,
    required String? personName,
    required bool isCollection,
  }) {
    if (isCollection) {
      return (personName != null && personName.isNotEmpty)
          ? 'تحصيل من $personName'
          : 'تحصيل سلفة';
    }

    var text = clause.replaceFirst(amountMatch, ' ');

    // Strip wallet phrases (avoid ASCII \b which doesn't match Arabic word boundaries)
    text = text.replaceAll(
      RegExp(
        r'(?:^|\s)(?:بـ?\s*|من\s+|على\s+|عن\s+طريق\s+)?(?:إنستاباي|انستاباي|إنستا باي|انستا باي|فودافون كاش|فودافون|كاش|بنك|فيزا|كارت)(?=\s|$)',
      ),
      ' ',
    );

    if (expenseType == ExpenseType.loan) {
      if (personName != null && personName.isNotEmpty) {
        return 'سلفة لـ$personName';
      }
      return 'سلفة';
    }

    // Strip leading spending verbs
    final verbsAlt = _spendingVerbs.map(RegExp.escape).join('|');
    text = text.replaceFirst(RegExp('^\\s*(?:$verbsAlt)(?:\\s+|\$)'), '');

    // Strip Egyptian filler words
    text = text
        .replaceAll(
          RegExp(r'(?:^|\s)(?:حاجات من|حاجة من|حاجه من|شوية|شويه)(?=\s|$)'),
          ' ',
        )
        .replaceAll(
          RegExp(r'(?:^|\s)(?:النهاردة|النهارده|امبارح)(?=\s|$)'),
          ' ',
        )
        .replaceAll(RegExp(r'(?:^|\s)(?:جنيه|جنية|ج\.م)(?=\s|$)'), ' ')
        .replaceAll(
          RegExp(r'(?:^|\s)(?:واحد|في الشارع|فالشارع)(?=\s|$)'),
          ' ',
        );

    text = text.replaceFirst(RegExp(r'^\s*(?:من|في)\s+'), '');
    text = text.replaceFirst(RegExp(r'^ال(?=سوبر\s+ماركت)'), '');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();

    if (expenseType == ExpenseType.charity) {
      if (text.isEmpty ||
          text == 'غلبان' ||
          text == 'واحد غلبان' ||
          text == 'فقير' ||
          text == 'محتاج') {
        return 'مساعدة';
      }
      if (text.contains('غلبان') && text.split(' ').length <= 2) {
        return 'مساعدة';
      }
      return text;
    }

    if (expenseType == ExpenseType.others) {
      if (text.isEmpty && personName != null) {
        return 'مدفوعات لـ$personName';
      }
      return text.isEmpty ? 'لشخص آخر' : text;
    }

    return text.isEmpty ? 'مصروف' : text;
  }
}

class _AmountMatch {
  const _AmountMatch(this.amount, this.matchedText);
  final double amount;
  final String matchedText;
}

class _Classification {
  const _Classification(this.type, this.personName, {this.isCollection = false});
  final ExpenseType type;
  final String? personName;
  final bool isCollection;
}

/// Result of microphone permission + speech recognizer initialization.
class VoiceInitResult {
  const VoiceInitResult({
    required this.ready,
    this.errorMessage,
    this.permanentlyDenied = false,
  });

  final bool ready;
  final String? errorMessage;
  final bool permanentlyDenied;
}

/// Wraps `speech_to_text` + `permission_handler` configured for Egyptian Arabic (`ar-EG`).
class VoiceInputService {
  VoiceInputService({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  String _selectedLocaleId = 'ar_EG';

  bool get isListening => _speech.isListening;

  Future<VoiceInitResult> ensureReady() async {
    final status = await Permission.microphone.status;
    PermissionStatus finalStatus = status;
    if (!status.isGranted) {
      finalStatus = await Permission.microphone.request();
    }

    if (finalStatus.isPermanentlyDenied) {
      return const VoiceInitResult(
        ready: false,
        permanentlyDenied: true,
        errorMessage:
            'تم رفض إذن الميكروفون نهائياً. افتح إعدادات التطبيق لتفعيل الميكروفون أو اكتب الجملة يدوياً.',
      );
    }

    if (!finalStatus.isGranted) {
      return const VoiceInitResult(
        ready: false,
        errorMessage:
            'التطبيق يحتاج إذن الميكروفون للتسجيل الصوتي. يمكنك المحاولة مرة أخرى أو الكتابة يدوياً.',
      );
    }

    final available = await _speech.initialize(
      onError: (_) {},
      onStatus: (_) {},
    );
    if (!available) {
      return const VoiceInitResult(
        ready: false,
        errorMessage:
            'خدمة التعرف على الصوت غير متاحة حالياً على هذا الجهاز. يمكنك كتابة الجملة بالعامية بالأسفل.',
      );
    }

    final locales = await _speech.locales();
    final egypt = locales.where(
      (l) => l.localeId.toLowerCase().replaceAll('-', '_') == 'ar_eg',
    );
    if (egypt.isNotEmpty) {
      _selectedLocaleId = egypt.first.localeId;
    } else {
      final anyArabic = locales.where(
        (l) => l.localeId.toLowerCase().startsWith('ar'),
      );
      if (anyArabic.isNotEmpty) {
        _selectedLocaleId = anyArabic.first.localeId;
      }
    }

    return const VoiceInitResult(ready: true);
  }

  Future<void> startListening({
    required void Function(String text, bool isFinal) onResult,
  }) async {
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: _selectedLocaleId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: true,
      ),
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
    }
  }
}
