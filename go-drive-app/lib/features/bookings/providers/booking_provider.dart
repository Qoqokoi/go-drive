import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/validators.dart';
import '../../vehicles/models/vehicle_model.dart';
import '../models/booking_model.dart';

class BookingProvider extends ChangeNotifier {
  final _dio = ApiClient().dio;

  List<BookingModel> _bookings = [];
  final Set<int> _busyBookingIds = {};
  bool _isLoading = false;
  String? _error;

  List<BookingModel> get bookings => _bookings;
  bool get isLoading => _isLoading;
  String? get error => _error;

  bool isBookingBusy(int bookingId) => _busyBookingIds.contains(bookingId);

  void clear() {
    _bookings = [];
    _busyBookingIds.clear();
    _isLoading = false;
    _error = null;
    notifyListeners();
  }

  Future<void> fetchBookings() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _dio.get('/bookings');
      final List raw = res.data['data'] ?? [];
      _bookings = raw.map((e) => BookingModel.fromJson(e)).toList();
    } catch (e) {
      _error = ApiClient.parseError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> createBooking({
    required VehicleModel vehicle,
    required DateTime startDate,
    required DateTime endDate,
    required bool withDriver,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      final df = DateFormat('yyyy-MM-dd');
      final res = await _dio.post('/bookings', data: {
        'vehicle_id': vehicle.id,
        'start_date': df.format(startDate),
        'end_date': df.format(endDate),
        'with_driver': withDriver,
      });

      final created = BookingModel.fromJson(res.data['data']);
      _bookings.insert(0, created);

      await NotificationService.show(
        id: created.id,
        title: 'Reservasi Berhasil (#${created.id})',
        body:
            '${vehicle.name} dipesan. Total ${AppValidators.formatRupiah(created.totalPrice)}. Segera unggah bukti bayar.',
      );
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> uploadReceipt(int bookingId, File imageFile) async {
    if (_busyBookingIds.contains(bookingId)) {
      return 'Sedang memproses unggahan untuk pesanan ini.';
    }

    final lower = imageFile.path.toLowerCase();
    if (!lower.endsWith('.jpg') &&
        !lower.endsWith('.jpeg') &&
        !lower.endsWith('.png')) {
      return 'Format file harus .jpg atau .png';
    }
    final sizeBytes = await imageFile.length();
    if (sizeBytes > 2 * 1024 * 1024) {
      return 'Ukuran gambar melebihi batas maksimal 2 MB';
    }

    _busyBookingIds.add(bookingId);
    _isLoading = true;
    notifyListeners();

    try {
      final formData = FormData.fromMap({
        'receipt': await MultipartFile.fromFile(
          imageFile.path,
          filename: imageFile.path.split(Platform.pathSeparator).last,
        ),
      });
      await _dio.post('/bookings/$bookingId/payment', data: formData);
      await fetchBookings();

      await NotificationService.show(
        id: bookingId,
        title: 'Bukti Pembayaran Terkirim (#$bookingId)',
        body: 'Pesanan #$bookingId sedang menunggu verifikasi admin.',
      );
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _busyBookingIds.remove(bookingId);
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> cancelBooking(int bookingId) async {
    if (_busyBookingIds.contains(bookingId)) {
      return 'Pesanan #$bookingId sedang diproses.';
    }

    _busyBookingIds.add(bookingId);
    notifyListeners();

    try {
      await _dio.put('/bookings/$bookingId/cancel');
      await fetchBookings();

      await NotificationService.show(
        id: bookingId,
        title: 'Pesanan #$bookingId Dibatalkan',
        body: 'Reservasi #$bookingId berhasil dibatalkan.',
      );
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _busyBookingIds.remove(bookingId);
      notifyListeners();
    }
  }

  Future<String?> verifyBooking(int bookingId, String status) async {
    if (_busyBookingIds.contains(bookingId)) {
      return 'Status pesanan #$bookingId sedang diperbarui.';
    }

    _busyBookingIds.add(bookingId);
    notifyListeners();

    try {
      await _dio.put('/bookings/$bookingId/verify', data: {'status': status});
      await fetchBookings();

      await NotificationService.show(
        id: bookingId,
        title: 'Status Pesanan #$bookingId Diperbarui',
        body: 'Status transaksi diubah menjadi $status.',
      );
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _busyBookingIds.remove(bookingId);
      notifyListeners();
    }
  }

  Future<({String? url, String? error})> getReceiptUrl(int bookingId) async {
    try {
      final res = await _dio.post('/bookings/$bookingId/receipt-link');
      final url = res.data['url'] as String?;
      if (url == null || url.isEmpty) {
        return (url: null, error: 'Server tidak mengembalikan tautan nota');
      }
      return (url: url, error: null);
    } catch (e) {
      return (url: null, error: ApiClient.parseError(e));
    }
  }
}
