import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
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
  int? _openingReceiptId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingProvider>().fetchBookings();
    });
  }

  Future<ImageSource?> _chooseImageSource() {
    return showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Ambil dari Kamera'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari Galeri'),
              onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickAndUpload(int bookingId) async {
    final source = await _chooseImageSource();
    if (source == null || !mounted) return;

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 75,
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Gagal membuka kamera/galeri pada perangkat ini.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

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

  Future<void> _confirmAndCancel(BookingModel item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Batalkan Pesanan #${item.id}?'),
        content: Text(
          'Reservasi ${item.vehicle?.name ?? 'Unit #${item.vehicleId}'} akan dibatalkan dan tidak dapat dikembalikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Tidak'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final err = await context.read<BookingProvider>().cancelBooking(item.id);
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Pesanan #${item.id} dibatalkan.'),
        backgroundColor: err == null ? Colors.orange.shade800 : Colors.red.shade700,
      ),
    );
  }

  Future<void> _openReceipt(int bookingId) async {
    setState(() => _openingReceiptId = bookingId);
    final res = await context.read<BookingProvider>().getReceiptUrl(bookingId);
    if (!mounted) return;
    setState(() => _openingReceiptId = null);

    if (res.error != null || res.url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Tautan nota tidak tersedia.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    final uri = Uri.tryParse(res.url!);
    if (uri == null || !uri.hasScheme) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Format tautan nota tidak valid.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }

    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        launched = await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      launched = false;
    }

    if (!mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Tidak dapat membuka browser untuk menampilkan nota.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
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
            b.status == 'DITOLAK' ||
            b.status == 'DIBATALKAN')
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
                      itemBuilder: (_, i) => _buildCard(list[i], provider),
                    ),
                  );
                }),
              ),
      ),
    );
  }

  Widget _buildCard(BookingModel item, BookingProvider provider) {
    final df = DateFormat('dd/MM/yyyy');
    final isOpening = _openingReceiptId == item.id;
    final isBusy = provider.isBookingBusy(item.id);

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
                'Transfer ke BCA 1234567890 a.n. Go-Drive Rental, lalu unggah bukti dari kamera/galeri (.jpg/.png, maks 2 MB):',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (item.status == 'MENUNGGU_BAYAR') ...[
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _pickAndUpload(item.id),
                    icon: const Icon(Icons.upload_file),
                    label: const Text('Unggah Bukti Transfer'),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                    ),
                    onPressed: isBusy ? null : () => _confirmAndCancel(item),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Batalkan'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: isOpening ? null : () => _openReceipt(item.id),
                  icon: isOpening
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.receipt_long_outlined),
                  label: const Text('Lihat / Cetak Nota'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
