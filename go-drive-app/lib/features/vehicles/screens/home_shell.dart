import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/services/notification_service.dart';
import '../../admin/screens/admin_dashboard_screen.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/screens/edit_profile_screen.dart';
import '../../bookings/providers/booking_provider.dart';
import '../../bookings/screens/history_screen.dart';
import 'catalog_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isAdmin = auth.user?.isAdmin ?? false;

    final pages = <Widget>[
      const CatalogScreen(),
      const HistoryScreen(),
      if (isAdmin) const AdminDashboardScreen(),
      _ProfileTab(auth: auth),
    ];

    final navItems = <BottomNavigationBarItem>[
      const BottomNavigationBarItem(
        icon: Icon(Icons.directions_car_outlined),
        label: 'Katalog',
      ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.receipt_long_outlined),
        label: 'Riwayat',
      ),
      if (isAdmin)
        const BottomNavigationBarItem(
          icon: Icon(Icons.admin_panel_settings_outlined),
          label: 'Admin',
        ),
      const BottomNavigationBarItem(
        icon: Icon(Icons.person_outline),
        label: 'Profil',
      ),
    ];

    final safeIndex = _index >= pages.length ? 0 : _index;

    return Scaffold(
      body: IndexedStack(index: safeIndex, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: safeIndex,
        onTap: (i) => setState(() => _index = i),
        items: navItems,
      ),
    );
  }
}

class _ProfileTab extends StatelessWidget {
  final AuthProvider auth;
  const _ProfileTab({required this.auth});

  Widget _badgeChip({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = auth.user;
    final isAdmin = user?.isAdmin ?? false;
    final isApproved = user?.isApproved ?? false;
    final isRejected = user?.isRejected ?? false;
    final avatarBytes = auth.avatarBytes;

    return Scaffold(
      appBar: AppBar(title: const Text('Profil Pengguna')),
      body: RefreshIndicator(
        onRefresh: () => auth.refreshProfile(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const EditProfileScreen()),
                ),
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 48,
                      backgroundImage:
                          avatarBytes != null ? MemoryImage(avatarBytes) : null,
                      child: avatarBytes == null
                          ? const Icon(Icons.person, size: 48)
                          : null,
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: Theme.of(context).colorScheme.primary,
                        child: const Icon(
                          Icons.camera_alt,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    user?.name ?? '-',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                if (isApproved) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.verified,
                    size: 22,
                    color: Colors.blue,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isAdmin)
                  _badgeChip(
                    icon: Icons.admin_panel_settings,
                    label: 'Admin',
                    bg: Colors.indigo.shade100,
                    fg: Colors.indigo.shade900,
                  ),
                if (isApproved)
                  _badgeChip(
                    icon: Icons.verified,
                    label: 'Verified',
                    bg: Colors.blue.shade100,
                    fg: Colors.blue.shade900,
                  )
                else if (isRejected)
                  _badgeChip(
                    icon: Icons.cancel,
                    label: 'Ditolak',
                    bg: Colors.red.shade100,
                    fg: Colors.red.shade900,
                  )
                else
                  _badgeChip(
                    icon: Icons.schedule,
                    label: 'Menunggu Verifikasi',
                    bg: Colors.amber.shade100,
                    fg: Colors.amber.shade900,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              user?.email ?? '-',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
            const SizedBox(height: 4),
            Text(
              'No. HP: ${(user?.phone ?? '').isEmpty ? '-' : user!.phone}',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600),
            ),
            if (!isApproved) ...[
              const SizedBox(height: 16),
              Container(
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
                    Text(
                      isRejected
                          ? 'Verifikasi akun ditolak. Perbarui foto KTP/SIM melalui Edit Profil agar bisa ditinjau ulang.'
                          : 'Akun menunggu persetujuan admin. Setelah disetujui, tanda centang biru Verified akan aktif dan fitur sewa terbuka.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isRejected
                            ? Colors.red.shade900
                            : Colors.amber.shade900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: () async {
                        await auth.refreshProfile();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Status akun diperbarui.')),
                        );
                      },
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('Cek Status'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const EditProfileScreen()),
              ),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit Profil & Foto'),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: () async {
                context.read<BookingProvider>().clear();
                await NotificationService.cancelAll();
                await auth.logout();
              },
              icon: const Icon(Icons.logout),
              label: const Text('Keluar Sesi (Logout)'),
            ),
          ],
        ),
      ),
    );
  }
}
