import 'package:flutter_test/flutter_test.dart';
import 'package:go_drive/core/utils/validators.dart';

void main() {
  group('AppValidators - Validasi Form', () {
    test('validateEmail menerima email valid dan menolak kosong/salah format', () {
      expect(AppValidators.validateEmail('user@godrive.com'), isNull);
      expect(AppValidators.validateEmail('  admin@godrive.id  '), isNull);
      expect(AppValidators.validateEmail(''), 'Email wajib diisi');
      expect(AppValidators.validateEmail('   '), 'Email wajib diisi');
      expect(AppValidators.validateEmail('bukan-email'), 'Format email tidak valid');
      expect(AppValidators.validateEmail('user@domain'), 'Format email tidak valid');
    });

    test('validatePassword mewajibkan minimal 6 karakter', () {
      expect(AppValidators.validatePassword('user123'), isNull);
      expect(AppValidators.validatePassword('123456'), isNull);
      expect(AppValidators.validatePassword(''), 'Kata sandi wajib diisi');
      expect(
        AppValidators.validatePassword('12345'),
        'Kata sandi minimal 6 karakter',
      );
    });

    test('validateRequired menolak string kosong atau spasi saja', () {
      expect(AppValidators.validateRequired('Avanza', 'Nama unit'), isNull);
      expect(AppValidators.validateRequired('', 'Nama'), 'Nama wajib diisi');
      expect(AppValidators.validateRequired('   ', 'Lokasi'), 'Lokasi wajib diisi');
    });
  });

  group('AppValidators - Kalkulasi & Format Harga', () {
    test('isValidDateRange hanya bernilai true jika tanggal selesai setelah mulai', () {
      final start = DateTime(2026, 12, 24);
      expect(AppValidators.isValidDateRange(start, DateTime(2026, 12, 26)), isTrue);
      expect(AppValidators.isValidDateRange(start, start), isFalse);
      expect(AppValidators.isValidDateRange(start, DateTime(2026, 12, 23)), isFalse);
    });

    test('calculateTotalPrice menghitung lepas kunci, dengan sopir, dan rentang invalid', () {
      final start = DateTime(2026, 12, 24);

      expect(
        AppValidators.calculateTotalPrice(
          pricePerDay: 350000,
          startDate: start,
          endDate: DateTime(2026, 12, 26),
          withDriver: false,
        ),
        700000,
      );

      expect(
        AppValidators.calculateTotalPrice(
          pricePerDay: 350000,
          startDate: start,
          endDate: DateTime(2026, 12, 27),
          withDriver: true,
        ),
        1500000,
      );

      expect(
        AppValidators.calculateTotalPrice(
          pricePerDay: 350000,
          startDate: start,
          endDate: start,
          withDriver: false,
        ),
        0,
      );

      expect(
        AppValidators.calculateTotalPrice(
          pricePerDay: 350000,
          startDate: DateTime(2026, 12, 24, 10),
          endDate: DateTime(2026, 12, 24, 14),
          withDriver: false,
        ),
        350000,
      );
    });

    test('formatRupiah memformat angka menjadi Rupiah tanpa desimal', () {
      String normalize(String s) => s.replaceAll('\u00A0', ' ');

      expect(normalize(AppValidators.formatRupiah(0)), 'Rp 0');
      expect(normalize(AppValidators.formatRupiah(350000)), 'Rp 350.000');
      expect(normalize(AppValidators.formatRupiah(1500000)), 'Rp 1.500.000');
    });
  });
}
