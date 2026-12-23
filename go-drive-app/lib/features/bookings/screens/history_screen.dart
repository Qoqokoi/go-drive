import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/validators.dart';
import '../models/booking_model.dart';
import '../providers/booking_provider.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingProvider>().fetchBookings();
    });
  }

  Future<void> _pickAndUpload(int bookingId) async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final err = await context
        .read<BookingProvider>()
        .uploadReceipt(bookingId, File(picked.path));
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Bukti transfer berhasil diunggah!'),
        backgroundColor: err == null ? Colors.green.shade700 : Colors.red.shade700,
      ),
    );
  }

  List<BookingModel> _filterByTab(List<BookingModel> all, int tabIndex) {
    if (tabIndex == 0) {
      return all.where((b) => b.status == 'MENUNGGU_BAYAR').toList();
    }
    if (tabIndex == 1) {
      return all.where((b) => b.status == 'MENUNGGU_VERIFIKASI').toList();
    }
    return all
        .where((b) =>
            b.status == 'DISETUJUI' ||
            b.status == 'SELESAI' ||
            b.status == 'DITOLAK')
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<BookingProvider>();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Riwayat & Pembayaran'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Belum Bayar'),
              Tab(text: 'Verifikasi'),
              Tab(text: 'Selesai/Lain'),
            ],
          ),
        ),
        body: provider.isLoading && provider.bookings.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: List.generate(3, (tabIdx) {
                  final list = _filterByTab(provider.bookings, tabIdx);
                  if (list.isEmpty) {
                    return RefreshIndicator(
                      onRefresh: provider.fetchBookings,
                      child: ListView(
                        children: const [
                          SizedBox(height: 160),
                          Center(child: Text('Belum ada transaksi pada tab ini.')),
                        ],
                      ),
                    );
                  }
                  return RefreshIndicator(
                    onRefresh: provider.fetchBookings,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: list.length,
                      itemBuilder: (_, i) => _buildCard(list[i]),
                    ),
                  );
                }),
              ),
      ),
    );
  }

  Widget _buildCard(BookingModel item) {
    final df = DateFormat('dd/MM/yyyy');
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.vehicle?.name ?? 'Unit #${item.vehicleId}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                Chip(label: Text(item.status)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Tanggal: ${df.format(item.startDate)} - ${df.format(item.endDate)}',
            ),
            Text('Layanan: ${item.withDriver ? 'Dengan Sopir' : 'Lepas Kunci'}'),
            const SizedBox(height: 6),
            Text(
              'Total: ${AppValidators.formatRupiah(item.totalPrice)}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            if (item.status == 'MENUNGGU_BAYAR') ...[
              const SizedBox(height: 8),
              const Text(
                'Transfer ke BCA 1234567890 a.n. Go-Drive Rental, lalu unggah bukti (.jpg/.png, maks 2 MB):',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () => _pickAndUpload(item.id),
                icon: const Icon(Icons.upload_file),
                label: const Text('Unggah Bukti Transfer'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

