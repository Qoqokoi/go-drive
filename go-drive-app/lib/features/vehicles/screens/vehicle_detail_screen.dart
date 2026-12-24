import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/validators.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookings/providers/booking_provider.dart';
import '../models/vehicle_model.dart';

class VehicleDetailScreen extends StatefulWidget {
  final VehicleModel vehicle;
  const VehicleDetailScreen({super.key, required this.vehicle});

  @override
  State<VehicleDetailScreen> createState() => _VehicleDetailScreenState();
}

class _VehicleDetailScreenState extends State<VehicleDetailScreen> {
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 1));
  bool _withDriver = false;

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );
    if (picked == null) return;

    if (!AppValidators.isValidDateRange(picked.start, picked.end)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rentang tanggal tidak valid (minimal sewa 1 hari).'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() {
      _startDate = picked.start;
      _endDate = picked.end;
    });
  }

  Future<void> _submitBooking() async {
    if (!AppValidators.isValidDateRange(_startDate, _endDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rentang tanggal sewa tidak valid.')),
      );
      return;
    }

    final bookingProvider = context.read<BookingProvider>();
    final err = await bookingProvider.createBooking(
      vehicle: widget.vehicle,
      startDate: _startDate,
      endDate: _endDate,
      withDriver: _withDriver,
    );

    if (!mounted) return;
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reservasi berhasil! Silakan unggah bukti transfer di Riwayat.'),
        ),
      );
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingProvider = context.watch<BookingProvider>();
    final auth = context.watch<AuthProvider>();
    final isApproved = auth.user?.isApproved ?? false;
    final isRejected = auth.user?.isRejected ?? false;

    final df = DateFormat('dd/MM/yyyy');
    final days = _endDate.difference(_startDate).inDays;
    final total = AppValidators.calculateTotalPrice(
      pricePerDay: widget.vehicle.pricePerDay,
      startDate: _startDate,
      endDate: _endDate,
      withDriver: _withDriver,
    );

    String ctaLabel = 'Pesan Sekarang';
    if (!widget.vehicle.isAvailable) {
      ctaLabel = 'Tidak Tersedia';
    } else if (isRejected) {
      ctaLabel = 'Akun Ditolak';
    } else if (!isApproved) {
      ctaLabel = 'Menunggu Verifikasi';
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.vehicle.name)),
      body: ListView(
        children: [
          AspectRatio(
            aspectRatio: 16 / 9,
            child: CachedNetworkImage(
              imageUrl: widget.vehicle.imageUrl,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) =>
                  const Center(child: Icon(Icons.directions_car, size: 60)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isApproved) ...[
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isRejected ? Colors.red.shade50 : Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isRejected
                            ? Colors.red.shade200
                            : Colors.amber.shade300,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isRejected ? Icons.cancel : Icons.schedule,
                              size: 18,
                              color: isRejected
                                  ? Colors.red.shade800
                                  : Colors.amber.shade900,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                isRejected
                                    ? 'Verifikasi akun ditolak. Perbarui KTP/SIM di menu Profil → Edit Profil.'
                                    : 'Akun menunggu verifikasi admin sebelum dapat menyewa kendaraan.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isRejected
                                      ? Colors.red.shade900
                                      : Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: () => auth.refreshProfile(),
                          icon: const Icon(Icons.refresh, size: 16),
                          label: const Text('Cek Status Verifikasi'),
                        ),
                      ],
                    ),
                  ),
                ],
                Text(
                  widget.vehicle.name,
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    Chip(label: Text(widget.vehicle.category)),
                    Chip(label: Text(widget.vehicle.transmission)),
                    Chip(label: Text('${widget.vehicle.seats} Kursi')),
                    Chip(label: Text('Lokasi: ${widget.vehicle.location}')),
                  ],
                ),
                const Divider(height: 28),
                Text(
                  'Rentang Tanggal Sewa',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _pickDateRange,
                  icon: const Icon(Icons.date_range),
                  label: Text(
                    '${df.format(_startDate)} - ${df.format(_endDate)} ($days hari)',
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Opsi Layanan',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                RadioListTile<bool>(
                  value: false,
                  groupValue: _withDriver,
                  onChanged: (v) => setState(() => _withDriver = v ?? false),
                  title: const Text('Lepas Kunci'),
                  subtitle: Text(
                    '${AppValidators.formatRupiah(widget.vehicle.pricePerDay)} / hari',
                  ),
                ),
                RadioListTile<bool>(
                  value: true,
                  groupValue: _withDriver,
                  onChanged: (v) => setState(() => _withDriver = v ?? true),
                  title: const Text('Dengan Sopir'),
                  subtitle: Text(
                    '+ ${AppValidators.formatRupiah(AppValidators.driverFeePerDay)} / hari',
                  ),
                ),
                const Divider(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Titik Pengambilan & Pengembalian'),
                  subtitle: Text(
                    'Garasi Go-Drive ${widget.vehicle.location} (Jl. Raya Siman KM 6, Ponorogo)',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        height: 80,
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total Estimasi', style: TextStyle(fontSize: 12)),
                  Text(
                    AppValidators.formatRupiah(total),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: (!widget.vehicle.isAvailable ||
                      !isApproved ||
                      bookingProvider.isLoading)
                  ? null
                  : _submitBooking,
              child: bookingProvider.isLoading
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(ctaLabel),
            ),
          ],
        ),
      ),
    );
  }
}
