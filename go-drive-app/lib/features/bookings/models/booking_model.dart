import '../../auth/models/user_model.dart';
import '../../vehicles/models/vehicle_model.dart';

class BookingModel {
  final int id;
  final int userId;
  final UserModel? user;
  final int vehicleId;
  final VehicleModel? vehicle;
  final DateTime startDate;
  final DateTime endDate;
  final bool withDriver;
  final int totalPrice;
  final String status;
  final String paymentProof;

  BookingModel({
    required this.id,
    required this.userId,
    this.user,
    required this.vehicleId,
    this.vehicle,
    required this.startDate,
    required this.endDate,
    required this.withDriver,
    required this.totalPrice,
    required this.status,
    required this.paymentProof,
  });

  factory BookingModel.fromJson(Map<String, dynamic> json) {
    return BookingModel(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num).toInt(),
      user: json['user'] != null ? UserModel.fromJson(json['user']) : null,
      vehicleId: (json['vehicle_id'] as num).toInt(),
      vehicle: json['vehicle'] != null
          ? VehicleModel.fromJson(json['vehicle'])
          : null,
      startDate: DateTime.parse(json['start_date']),
      endDate: DateTime.parse(json['end_date']),
      withDriver: json['with_driver'] ?? false,
      totalPrice: (json['total_price'] as num).toInt(),
      status: json['status'] ?? 'MENUNGGU_BAYAR',
      paymentProof: json['payment_proof'] ?? '',
    );
  }
}

