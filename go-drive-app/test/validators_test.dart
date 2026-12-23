import 'package:flutter_test/flutter_test.dart';
import 'package:go_drive/core/utils/validators.dart';

void main() {
  group('Go-Drive Business Logic & Validation Tests', () {
    test('TC-04: Kalkulasi otomatis total biaya sewa 3 hari lepas kunci', () {
      final total = AppValidators.calculateTotalPrice(
        pricePerDay: 350000,
        startDate: DateTime(2026, 12, 24),
        endDate: DateTime(2026, 12, 27),
        withDriver: false,
      );
      expect(total, 1050000);
    });

    test('Kalkulasi biaya sewa dengan sopir menambah Rp 150.000/hari', () {
      final total = AppValidators.calculateTotalPrice(
        pricePerDay: 350000,
        startDate: DateTime(2026, 12, 24),
        endDate: DateTime(2026, 12, 26),
        withDriver: true,
      );
      expect(total, 1000000);
    });

    test('TC-05: Tanggal pengembalian lebih awal dari tanggal mulai ditolak', () {
      final valid = AppValidators.isValidDateRange(
        DateTime(2026, 12, 27),
        DateTime(2026, 12, 24),
      );
      expect(valid, isFalse);
    });

    test('Validasi format email dan panjang password', () {
      expect(AppValidators.validateEmail('bukan-email'), isNotNull);
      expect(AppValidators.validateEmail('user@godrive.com'), isNull);
      expect(AppValidators.validatePassword('123'), isNotNull);
      expect(AppValidators.validatePassword('user123'), isNull);
    });
  });
}

