import 'package:intl/intl.dart';

class AppValidators {
  static const int driverFeePerDay = 150000;

  static String? validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Email wajib diisi';
    }
    final regex = RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$');
    if (!regex.hasMatch(value.trim())) {
      return 'Format email tidak valid';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Kata sandi wajib diisi';
    }
    if (value.length < 6) {
      return 'Kata sandi minimal 6 karakter';
    }
    return null;
  }

  static String? validateRequired(String? value, String label) {
    if (value == null || value.trim().isEmpty) {
      return '$label wajib diisi';
    }
    return null;
  }

  static bool isValidDateRange(DateTime start, DateTime end) {
    return end.isAfter(start);
  }

  static int calculateTotalPrice({
    required int pricePerDay,
    required DateTime startDate,
    required DateTime endDate,
    required bool withDriver,
  }) {
    if (!isValidDateRange(startDate, endDate)) return 0;
    final days = endDate.difference(startDate).inDays;
    final effectiveDays = days < 1 ? 1 : days;
    final rate = withDriver ? pricePerDay + driverFeePerDay : pricePerDay;
    return effectiveDays * rate;
  }

  static String formatRupiah(int amount) {
    return NumberFormat.currency(
      locale: 'id_ID',
      symbol: 'Rp ',
      decimalDigits: 0,
    ).format(amount);
  }
}
