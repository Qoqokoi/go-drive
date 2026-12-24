import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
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
  final _picker = ImagePicker();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _seatsCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _imageCtrl;
  late final TextEditingController _locationCtrl;

  String _category = 'SUV';
  String _transmission = 'Automatic';
  bool _isAvailable = true;
  bool _saving = false;
  File? _selectedImage;
  int? _savedVehicleId;

  @override
  void initState() {
    super.initState();
    final v = widget.vehicle;
    _savedVehicleId = v?.id;
    _nameCtrl = TextEditingController(text: v?.name ?? '');
    _seatsCtrl = TextEditingController(text: (v?.seats ?? 5).toString());
    _priceCtrl = TextEditingController(text: (v?.pricePerDay ?? 350000).toString());
    _imageCtrl = TextEditingController(text: v?.imageUrl ?? '');
    _locationCtrl = TextEditingController(text: v?.location ?? 'Ponorogo');
    _category = v?.category ?? 'SUV';
    _transmission = v?.transmission ?? 'Automatic';
    _isAvailable = v?.isAvailable ?? true;
    _imageCtrl.addListener(_onImageUrlChanged);
  }

  void _onImageUrlChanged() {
    if (_selectedImage == null) setState(() {});
  }

  @override
  void dispose() {
    _imageCtrl.removeListener(_onImageUrlChanged);
    _nameCtrl.dispose();
    _seatsCtrl.dispose();
    _priceCtrl.dispose();
    _imageCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      imageQuality: 75,
    );
    if (picked == null || !mounted) return;
    setState(() => _selectedImage = File(picked.path));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    final res = await context.read<VehicleProvider>().saveVehicleWithResult(
          id: _savedVehicleId,
          name: _nameCtrl.text,
          category: _category,
          transmission: _transmission,
          seats: int.parse(_seatsCtrl.text),
          pricePerDay: int.parse(_priceCtrl.text),
          imageUrl: _imageCtrl.text,
          location: _locationCtrl.text,
          isAvailable: _isAvailable,
          imageFile: _selectedImage,
        );

    if (!mounted) return;
    setState(() {
      _saving = false;
      _savedVehicleId = res.id ?? _savedVehicleId;
    });

    if (res.error == null) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.error!), backgroundColor: Colors.red.shade700),
      );
    }
  }

  Widget _buildImagePreview() {
    final url = _imageCtrl.text.trim();
    Widget content;

    if (_selectedImage != null) {
      content = Image.file(_selectedImage!, fit: BoxFit.cover);
    } else if (url.isNotEmpty) {
      content = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(Icons.broken_image_outlined, size: 40, color: Colors.grey),
        ),
      );
    } else {
      content = const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.directions_car_outlined, size: 40, color: Colors.grey),
            SizedBox(height: 6),
            Text('Belum ada foto dipilih', style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 170,
        width: double.infinity,
        color: Colors.grey.shade200,
        child: content,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = _savedVehicleId != null;
    final selectedName =
        _selectedImage?.path.split(Platform.pathSeparator).last;

    return Scaffold(
      appBar: AppBar(title: Text(isEdit ? 'Ubah Armada' : 'Tambah Armada')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildImagePreview(),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _saving ? null : _pickImage,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: Text(
                      _selectedImage == null
                          ? 'Pilih Foto dari Galeri'
                          : 'Ganti Foto',
                    ),
                  ),
                ),
                if (_selectedImage != null) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() => _selectedImage = null),
                    child: const Text('Batal'),
                  ),
                ],
              ],
            ),
            if (selectedName != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'File siap diunggah: $selectedName',
                  style: TextStyle(fontSize: 12, color: Colors.green.shade700),
                ),
              ),
            const SizedBox(height: 12),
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
              initialValue: _category,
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
              initialValue: _transmission,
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
              enabled: _selectedImage == null,
              decoration: InputDecoration(
                labelText: 'Atau URL Foto (Opsional)',
                helperText: _selectedImage != null
                    ? 'Otomatis memakai foto yang dipilih dari galeri'
                    : 'Kosongkan jika ingin mengunggah dari galeri (.jpg/.png/.webp, maks 2 MB)',
                border: const OutlineInputBorder(),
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
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(isEdit ? 'Simpan Perubahan' : 'Tambah Kendaraan'),
            ),
          ],
        ),
      ),
    );
  }
}
