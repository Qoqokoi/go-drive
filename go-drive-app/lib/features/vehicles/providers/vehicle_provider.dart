import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/weather_service.dart';
import '../models/vehicle_model.dart';

class VehicleProvider extends ChangeNotifier {
  final _dio = ApiClient().dio;
  final _weatherService = WeatherService();

  static const int _maxImageBytes = 2 * 1024 * 1024;

  List<VehicleModel> _vehicles = [];
  WeatherInfo? _weather;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  bool _fromCache = false;
  String? _error;

  int _page = 1;
  int _totalPages = 1;
  String _selectedCategory = 'Semua';
  String _searchQuery = '';

  List<VehicleModel> get vehicles => _vehicles;
  WeatherInfo? get weather => _weather;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  bool get fromCache => _fromCache;
  bool get hasMore => _page < _totalPages;
  String? get error => _error;
  String get selectedCategory => _selectedCategory;

  Future<void> initCatalog() async {
    await Future.wait([
      fetchVehicles(refresh: true),
      loadWeather(),
    ]);
  }

  Future<void> loadWeather() async {
    _weather = await _weatherService.getPickupWeather();
    notifyListeners();
  }

  Future<void> setCategory(String category) async {
    _selectedCategory = category;
    await fetchVehicles(refresh: true);
  }

  Future<void> setSearch(String query) async {
    _searchQuery = query.trim();
    await fetchVehicles(refresh: true);
  }

  Future<void> fetchVehicles({bool refresh = false}) async {
    if (refresh) {
      _page = 1;
      _isLoading = true;
      _error = null;
      _fromCache = false;
      notifyListeners();
    } else {
      if (_isLoadingMore || !hasMore) return;
      _isLoadingMore = true;
      _page += 1;
      notifyListeners();
    }

    try {
      final res = await _dio.get('/vehicles', queryParameters: {
        'page': _page,
        'limit': 6,
        if (_selectedCategory != 'Semua') 'category': _selectedCategory,
        if (_searchQuery.isNotEmpty) 'search': _searchQuery,
      });

      final List raw = res.data['data'] ?? [];
      final fetched = raw.map((e) => VehicleModel.fromJson(e)).toList();
      _totalPages = (res.data['total_pages'] as num?)?.toInt() ?? 1;

      if (refresh) {
        _vehicles = fetched;
        if (_selectedCategory == 'Semua' && _searchQuery.isEmpty) {
          await StorageService.saveVehiclesCache(
            jsonEncode(fetched.map((v) => v.toJson()).toList()),
          );
        }
      } else {
        _vehicles.addAll(fetched);
      }
      _error = null;
    } catch (e) {
      _error = ApiClient.parseError(e);
      if (refresh && _vehicles.isEmpty) {
        final cached = await StorageService.getVehiclesCache();
        if (cached != null) {
          final List raw = jsonDecode(cached);
          _vehicles = raw.map((e) => VehicleModel.fromJson(e)).toList();
          _fromCache = true;
        }
      } else if (!refresh) {
        _page -= 1;
      }
    } finally {
      _isLoading = false;
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  Future<String?> _validateImageFile(File imageFile) async {
    final lower = imageFile.path.toLowerCase();
    final validExt = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
    if (!validExt) {
      return 'Format foto harus .jpg, .png, atau .webp';
    }
    final sizeBytes = await imageFile.length();
    if (sizeBytes > _maxImageBytes) {
      return 'Ukuran foto melebihi batas maksimal 2 MB';
    }
    return null;
  }

  Future<String?> uploadVehicleImage(int vehicleId, File imageFile) async {
    final invalid = await _validateImageFile(imageFile);
    if (invalid != null) return invalid;

    try {
      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          imageFile.path,
          filename: imageFile.path.split(Platform.pathSeparator).last,
        ),
      });
      await _dio.post('/vehicles/$vehicleId/image', data: formData);
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    }
  }

  Future<({int? id, String? error})> saveVehicleWithResult({
    int? id,
    required String name,
    required String category,
    required String transmission,
    required int seats,
    required int pricePerDay,
    required String imageUrl,
    required String location,
    bool isAvailable = true,
    File? imageFile,
  }) async {
    if (imageFile != null) {
      final invalid = await _validateImageFile(imageFile);
      if (invalid != null) return (id: id, error: invalid);
    }

    int? savedId = id;
    try {
      final payload = <String, dynamic>{
        'name': name.trim(),
        'category': category,
        'transmission': transmission,
        'seats': seats,
        'price_per_day': pricePerDay,
        'location': location.trim(),
        'is_available': isAvailable,
        if (imageFile == null) 'image_url': imageUrl.trim(),
      };

      if (savedId == null) {
        final res = await _dio.post('/vehicles', data: payload);
        savedId = (res.data['data']?['id'] as num?)?.toInt();
      } else {
        await _dio.put('/vehicles/$savedId', data: payload);
      }

      if (imageFile != null && savedId != null) {
        final uploadErr = await uploadVehicleImage(savedId, imageFile);
        await fetchVehicles(refresh: true);
        if (uploadErr != null) {
          return (
            id: savedId,
            error: 'Data armada tersimpan, tetapi foto gagal diunggah: $uploadErr',
          );
        }
        return (id: savedId, error: null);
      }

      await fetchVehicles(refresh: true);
      return (id: savedId, error: null);
    } catch (e) {
      return (id: savedId, error: ApiClient.parseError(e));
    }
  }

  Future<String?> saveVehicle({
    int? id,
    required String name,
    required String category,
    required String transmission,
    required int seats,
    required int pricePerDay,
    required String imageUrl,
    required String location,
    bool isAvailable = true,
  }) async {
    final res = await saveVehicleWithResult(
      id: id,
      name: name,
      category: category,
      transmission: transmission,
      seats: seats,
      pricePerDay: pricePerDay,
      imageUrl: imageUrl,
      location: location,
      isAvailable: isAvailable,
    );
    return res.error;
  }

  Future<String?> deleteVehicle(int id) async {
    try {
      await _dio.delete('/vehicles/$id');
      _vehicles.removeWhere((v) => v.id == id);
      notifyListeners();
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    }
  }
}
