import 'package:intl/intl.dart';

class Formatters {
  const Formatters._();

  static final NumberFormat _inrFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  static final NumberFormat _inrCompact = NumberFormat.compactCurrency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 1,
  );

  static String inr(num amount) => _inrFormat.format(amount);

  static String inrCompact(num amount) => _inrCompact.format(amount);

  /// Converts a UTC DateTime to IST (UTC+05:30) cleanly without platform TZ dependencies.
  static DateTime toIst(DateTime dt) => dt.toUtc().add(const Duration(hours: 5, minutes: 30));

  static String dateIst(DateTime dt) => DateFormat('dd MMM yyyy').format(toIst(dt));

  static String dateTimeIst(DateTime dt) => DateFormat('dd MMM yyyy, hh:mm a').format(toIst(dt));

  static String monthYear(DateTime dt) => DateFormat('MMMM yyyy').format(dt);
}

class Validators {
  const Validators._();

  static final RegExp _indianMobile = RegExp(r'^(?:\+91|91|0)?([6-9]\d{9})$');
  static final RegExp _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _pincode = RegExp(r'^[1-9][0-9]{5}$');

  static String? requiredField(String? value, [String label = 'This field']) {
    if (value == null || value.trim().isEmpty) return '$label is required';
    return null;
  }

  static String? email(String? value, {bool required = true}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Email is required' : null;
    if (!_email.hasMatch(v)) return 'Enter a valid email address';
    return null;
  }

  static String? indianMobile(String? value, {bool required = true}) {
    final v = value?.trim().replaceAll(RegExp(r'[\s-]'), '') ?? '';
    if (v.isEmpty) return required ? 'Mobile number is required' : null;
    if (!_indianMobile.hasMatch(v)) {
      return 'Enter a valid 10-digit Indian mobile number';
    }
    return null;
  }

  static String? normalizeIndianMobile(String? value) {
    final v = value?.trim().replaceAll(RegExp(r'[\s-]'), '') ?? '';
    final match = _indianMobile.firstMatch(v);
    if (match == null) return null;
    return '+91${match.group(1)}';
  }

  static String? pincode(String? value) {
    final v = value?.trim() ?? '';
    if (!_pincode.hasMatch(v)) return 'Enter a valid 6-digit Indian pincode';
    return null;
  }

  static String? positiveAmount(String? value) {
    final parsed = double.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed <= 0) return 'Enter an amount greater than 0';
    return null;
  }
}
