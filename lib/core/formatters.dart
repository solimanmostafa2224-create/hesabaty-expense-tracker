import 'package:intl/intl.dart';

/// Egyptian currency and Arabic date/time formatting helpers.
class HesabatyFormatters {
  HesabatyFormatters._();

  static final NumberFormat _intFormat = NumberFormat('#,##0', 'en_US');
  static final NumberFormat _decimalFormat = NumberFormat('#,##0.##', 'en_US');

  static const List<String> _arabicMonths = <String>[
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Formats an amount in Egyptian Pounds, e.g. `15,000 ج.م` or `70.5 ج.م`.
  static String formatEgp(double amount) {
    final isNegative = amount < 0;
    final absVal = amount.abs();
    final isWhole = (absVal - absVal.roundToDouble()).abs() < 0.005;
    final numStr = isWhole
        ? _intFormat.format(absVal.round())
        : _decimalFormat.format(absVal);
    return isNegative ? '-$numStr ج.م' : '$numStr ج.م';
  }

  /// Formats a numeric value without the currency unit.
  static String formatNumber(double amount) {
    final isWhole = (amount - amount.roundToDouble()).abs() < 0.005;
    return isWhole
        ? _intFormat.format(amount.round())
        : _decimalFormat.format(amount);
  }

  /// Formats time in 12-hour Arabic style: e.g. `10:30 م` or `09:15 ص`.
  static String formatTime12h(DateTime dt) {
    final period = dt.hour >= 12 ? 'م' : 'ص';
    var hour12 = dt.hour % 12;
    if (hour12 == 0) hour12 = 12;
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$hour12:$minute $period';
  }

  /// Formats short date in Arabic: e.g. `اليوم` / `أمس` / `12 ديسمبر`.
  static String formatArabicDay(DateTime dt, {DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    return '${dt.day} ${_arabicMonths[dt.month - 1]}';
  }

  /// Formats date and time together, e.g. `اليوم • 10:30 م`.
  static String formatArabicDateTime(DateTime dt, {DateTime? now}) {
    return '${formatArabicDay(dt, now: now)} • ${formatTime12h(dt)}';
  }

  /// Formats subtle backup status string, e.g. `"آخر نسخ احتياطي: اليوم 10:30 م"`.
  static String formatBackupStatus(DateTime? lastBackup, {DateTime? now}) {
    if (lastBackup == null) {
      return 'آخر نسخ احتياطي: لم يتم النسخ بعد';
    }
    return 'آخر نسخ احتياطي: ${formatArabicDay(lastBackup, now: now)} ${formatTime12h(lastBackup)}';
  }
}
