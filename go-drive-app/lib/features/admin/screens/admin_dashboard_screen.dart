import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/validators.dart';
import '../../bookings/models/booking_model.dart';
import '../../bookings/providers/booking_provider.dart';
import '../../vehicles/providers/vehicle_provider.dart';
import 'vehicle_form_screen.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({super.key});

  void _showReceiptDialog(BuildContext context, BookingModel booking) {
    Widget content = const Text('Belum ada bukti pembayaran.');
    if (booking.paymentProof.contains(',')) {
      try {
        final bytes = base64Decode(booking.paymentProof.split(',').last);
        content = Image.memory(bytes, fit: BoxFit.contain);
      } catch (_) {
        content = const Text('Gagal memuat gambar bukti transfer.');
      }
    }
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Bukti Transfer #${booking.id}'),
        content: SizedBox(width: 300, child: content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicleProv = context.watch<VehicleProvider>();
    final bookingProv = context.watch<BookingProvider>();

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Panel Admin Go-Drive'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.directions_car), text: 'Kelola Armada'),
              Tab(icon: Icon(Icons.verified), text: 'Verifikasi Bayar'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const VehicleFormScreen()),
          ),
          icon: const Icon(Icons.add),
          label: const Text('Tambah Unit'),
        ),
        body: TabBarView(
          children: [
            // TAB 1: CRUD Armada
            RefreshIndicator(
              onRefresh: () => vehicleProv.fetchVehicles(refresh: true),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 80),
                itemCount: vehicleProv.vehicles.length,
                itemBuilder: (_, i) {
                  final v = vehicleProv.vehicles[i];
                  return Card(
                    child: ListTile(
                      title: Text(v.name),
                      subtitle: Text(
                        '${v.category} • ${AppValidators.formatRupiah(v.pricePerDay)}/hari • ${v.isAvailable ? 'Tersedia' : 'Disewa'}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => VehicleFormScreen(vehicle: v),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () async {
                              final err = await vehicleProv.deleteVehicle(v.id);
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(err ?? 'Unit dihapus')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // TAB 2: Verifikasi Pembayaran
            RefreshIndicator(
              onRefresh: bookingProv.fetchBookings,
              child: ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: bookingProv.bookings.length,
                itemBuilder: (_, i) {
                  final b = bookingProv.bookings[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${b.id} • ${b.vehicle?.name ?? 'Unit'} (${b.user?.name ?? 'User'})',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Status: ${b.status} • ${AppValidators.formatRupiah(b.totalPrice)}',
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              if (b.paymentProof.isNotEmpty)
                                OutlinedButton(
                                  onPressed: () => _showReceiptDialog(context, b),
                                  child: const Text('Lihat Bukti'),
                                ),
                              if (b.status == 'MENUNGGU_VERIFIKASI') ...[
                                FilledButton(
                                  onPressed: () async {
                                    await bookingProv.verifyBooking(b.id, 'DISETUJUI');
                                    if (context.mounted) {
                                      context
                                          .read<VehicleProvider>()
                                          .fetchVehicles(refresh: true);
                                    }
                                  },
                                  child: const Text('Setujui'),
                                ),
                                OutlinedButton(
                                  onPressed: () =>
                                      bookingProv.verifyBooking(b.id, 'DITOLAK'),
                                  child: const Text('Tolak'),
                                ),
                              ],
                              if (b.status == 'DISETUJUI')
                                FilledButton.tonal(
                                  onPressed: () async {
                                    await bookingProv.verifyBooking(b.id, 'SELESAI');
                                    if (context.mounted) {
                                      context
                                          .read<VehicleProvider>()
                                          .fetchVehicles(refresh: true);
                                    }
                                  },
                                  child: const Text('Tandai Selesai'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

