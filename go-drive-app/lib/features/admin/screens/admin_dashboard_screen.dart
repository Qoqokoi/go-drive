import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/validators.dart';
import '../../auth/models/user_model.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookings/models/booking_model.dart';
import '../../bookings/providers/booking_provider.dart';
import '../../vehicles/providers/vehicle_provider.dart';
import 'vehicle_form_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().fetchUsers();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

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

  Future<({Uint8List? avatar, Uint8List? identity})> _loadUserDocs(
    AuthProvider authProv,
    UserModel user,
  ) async {
    final avatarFut = user.hasAvatar
        ? authProv.fetchAvatarBytes(user.id)
        : Future<Uint8List?>.value(null);
    final identityFut = user.hasIdentityPhoto
        ? authProv.fetchIdentityPhotoBytes(user.id)
        : Future<Uint8List?>.value(null);
    final results = await Future.wait([avatarFut, identityFut]);
    return (avatar: results[0], identity: results[1]);
  }

  void _showIdentityDialog(BuildContext context, UserModel user) {
    final authProv = context.read<AuthProvider>();
    final future = _loadUserDocs(authProv, user);

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Dokumen: ${user.name}'),
        content: SizedBox(
          width: 300,
          child: SingleChildScrollView(
            child: FutureBuilder<({Uint8List? avatar, Uint8List? identity})>(
              future: future,
              builder: (_, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const SizedBox(
                    height: 140,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final avatar = snap.data?.avatar;
                final identity = snap.data?.identity;
                if ((avatar == null || avatar.isEmpty) &&
                    (identity == null || identity.isEmpty)) {
                  return const Text('Belum ada foto profil atau identitas.');
                }
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (avatar != null && avatar.isNotEmpty) ...[
                      const Text(
                        'Foto Profil (Wajah)',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            avatar,
                            height: 140,
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (identity != null && identity.isNotEmpty) ...[
                      const Text(
                        'Foto Identitas (KTP / SIM)',
                        style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                      const SizedBox(height: 6),
                      Image.memory(identity, fit: BoxFit.contain),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteUser(BuildContext context, UserModel user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Hapus Akun ${user.name}?'),
        content: const Text(
          'Akun beserta riwayat transaksi non-aktif milik pengguna ini akan dihapus permanen. Pengguna dengan transaksi aktif (menunggu verifikasi / disetujui) tidak bisa dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final err = await context.read<AuthProvider>().deleteUser(user.id);
    if (!context.mounted) return;

    if (err == null) {
      context.read<BookingProvider>().fetchBookings();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'Akun ${user.name} dihapus.'),
        backgroundColor: err == null ? Colors.green.shade700 : Colors.red.shade700,
      ),
    );
  }

  Widget _buildVerificationBadge(String status) {
    late final IconData icon;
    late final String label;
    late final Color bg;
    late final Color fg;

    switch (status) {
      case 'APPROVED':
        icon = Icons.verified;
        label = 'Verified';
        bg = Colors.blue.shade100;
        fg = Colors.blue.shade900;
        break;
      case 'REJECTED':
        icon = Icons.cancel;
        label = 'Ditolak';
        bg = Colors.red.shade100;
        fg = Colors.red.shade900;
        break;
      default:
        icon = Icons.schedule;
        label = 'Pending';
        bg = Colors.amber.shade100;
        fg = Colors.amber.shade900;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final vehicleProv = context.watch<VehicleProvider>();
    final bookingProv = context.watch<BookingProvider>();
    final authProv = context.watch<AuthProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel Admin Go-Drive'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.directions_car), text: 'Armada'),
            Tab(icon: Icon(Icons.verified), text: 'Bayar'),
            Tab(icon: Icon(Icons.badge_outlined), text: 'Verif User'),
          ],
        ),
      ),
      floatingActionButton: _tabController.index == 0
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const VehicleFormScreen()),
              ),
              icon: const Icon(Icons.add),
              label: const Text('Tambah Unit'),
            )
          : null,
      body: TabBarView(
        controller: _tabController,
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
                final phone = b.user?.phone ?? '';
                final isBusy = bookingProv.isBookingBusy(b.id);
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
                        if (phone.isNotEmpty) Text('HP: $phone'),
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
                                onPressed: isBusy
                                    ? null
                                    : () async {
                                        await bookingProv.verifyBooking(
                                          b.id,
                                          'DISETUJUI',
                                        );
                                        if (context.mounted) {
                                          context
                                              .read<VehicleProvider>()
                                              .fetchVehicles(refresh: true);
                                        }
                                      },
                                child: const Text('Setujui'),
                              ),
                              OutlinedButton(
                                onPressed: isBusy
                                    ? null
                                    : () => bookingProv.verifyBooking(
                                          b.id,
                                          'DITOLAK',
                                        ),
                                child: const Text('Tolak'),
                              ),
                            ],
                            if (b.status == 'DISETUJUI')
                              FilledButton.tonal(
                                onPressed: isBusy
                                    ? null
                                    : () async {
                                        await bookingProv.verifyBooking(
                                          b.id,
                                          'SELESAI',
                                        );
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

          // TAB 3: Verifikasi & Hapus Pengguna
          RefreshIndicator(
            onRefresh: authProv.fetchUsers,
            child: authProv.isLoadingUsers && authProv.users.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : authProv.users.isEmpty
                    ? ListView(
                        children: const [
                          SizedBox(height: 140),
                          Center(child: Text('Belum ada akun pelanggan terdaftar.')),
                        ],
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(12),
                        itemCount: authProv.users.length,
                        itemBuilder: (_, i) {
                          final u = authProv.users[i];
                          final isBusy = authProv.isUserBusy(u.id);
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          u.name,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                      ),
                                      _buildVerificationBadge(u.verificationStatus),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(u.email),
                                  Text('HP: ${u.phone.isEmpty ? '-' : u.phone}'),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      if (u.hasIdentityPhoto || u.hasAvatar)
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _showIdentityDialog(context, u),
                                          icon: const Icon(Icons.badge_outlined, size: 18),
                                          label: const Text('Lihat Dokumen'),
                                        ),
                                      if (u.verificationStatus != 'APPROVED')
                                        FilledButton(
                                          onPressed: isBusy
                                              ? null
                                              : () async {
                                                  final err =
                                                      await authProv.verifyUser(
                                                    u.id,
                                                    'APPROVED',
                                                  );
                                                  if (!context.mounted) return;
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        err ??
                                                            '${u.name} disetujui',
                                                      ),
                                                    ),
                                                  );
                                                },
                                          child: const Text('Setujui'),
                                        ),
                                      if (u.verificationStatus != 'REJECTED')
                                        OutlinedButton(
                                          onPressed: isBusy
                                              ? null
                                              : () async {
                                                  final err =
                                                      await authProv.verifyUser(
                                                    u.id,
                                                    'REJECTED',
                                                  );
                                                  if (!context.mounted) return;
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        err ??
                                                            '${u.name} ditolak',
                                                      ),
                                                    ),
                                                  );
                                                },
                                          child: const Text('Tolak'),
                                        ),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red.shade700,
                                        ),
                                        onPressed: isBusy
                                            ? null
                                            : () =>
                                                _confirmDeleteUser(context, u),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 18,
                                        ),
                                        label: const Text('Hapus'),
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
    );
  }
}
