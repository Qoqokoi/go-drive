import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/utils/validators.dart';
import '../../vehicles/models/vehicle_model.dart';
import '../../vehicles/providers/vehicle_provider.dart';

class VehicleFormScreen extends StatefulWidget {
  final VehicleModel? vehicle;
  const VehicleFormScreen({super.key, this.vehicle});

  @override
  State<VehicleFormScreen> createState() => _VehicleFormScreenState();
}

class _VehicleFormScreenState extends State<VehicleFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _seatsCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _imageCtrl;
  late final TextEditingController _locationCtrl;
  String _category = 'SUV';
  String _transmission = 'Automatic';
  bool _isAvailable = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _seatsCtrl = TextEditingController(text: (v?.seats ?? 5).toString());
    _priceCtrl = TextEditingController(text: (v?.pricePerDay ?? 350000).toString());
    _imageCtrl = TextEditingController(
      text: v?.imageUrl ??
          'https://images.unsplash.com/photo-1549317661-bd32c8ce0db2?w=800',
    );
    _locationCtrl = TextEditingController(text: v?.location ?? 'Ponorogo');
    _category = v?.category ?? 'SUV';
    _transmission = v?.transmission ?? 'Automatic';
    _isAvailable = v?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _seatsCtrl.dispose();
    _priceCtrl.dispose();
    _imageCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final err = await context.read<VehicleProvider>().saveVehicle(
          id: widget.vehicle?.id,
          name: _nameCtrl.text,
          category: _category,
          transmission: _transmission,
          seats: int.parse(_seatsCtrl.text),
          pricePerDay: int.parse(_priceCtrl.text),
          imageUrl: _imageCtrl.text,
          location: _locationCtrl.text,
          isAvailable: _isAvailable,
        );

    if (!mounted) return;
    setState(() => _saving = false);
    if (err == null) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.vehicle != null;
    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Ubah Armada' : 'Tambah Armada')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Nama Kendaraan',
                border: OutlineInputBorder(),
              ),
              validator: (v) => AppValidators.validateRequired(v, 'Nama unit'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Kategori',
                border: OutlineInputBorder(),
              ),
              items: const ['SUV', 'MPV', 'Sedan', 'City Car']
                  .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                  .toList(),
              onChanged: (v) => setState(() => _category = v ?? 'SUV'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _transmission,
              decoration: const InputDecoration(
                labelText: 'Transmisi',
                border: OutlineInputBorder(),
              ),
              items: const ['Automatic', 'Manual']
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _transmission = v ?? 'Automatic'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _seatsCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Kapasitas Kursi',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                if (n == null || n < 2) return 'Minimal 2 kursi';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _priceCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Tarif per Hari (Rp)',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                if (n == null || n <= 0) return 'Tarif harus lebih dari 0';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _locationCtrl,
              decoration: const InputDecoration(
                labelText: 'Lokasi Unit',
                border: OutlineInputBorder(),
              ),
              validator: (v) => AppValidators.validateRequired(v, 'Lokasi'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _imageCtrl,
              decoration: const InputDecoration(
                labelText: 'URL Foto Kendaraan',
                border: OutlineInputBorder(),
              ),
            ),
            SwitchListTile(
              title: const Text('Unit Tersedia (Available)'),
              value: _isAvailable,
              onChanged: (v) => setState(() => _isAvailable = v),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _saving
                  ? const CircularProgressIndicator(color: Colors.white)
                  : Text(isEdit ? 'Simpan Perubahan' : 'Tambah Kendaraan'),
            ),
          ],
        ),
      ),
    );
  }
}

