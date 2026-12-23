import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/weather_service.dart';
import '../models/vehicle_model.dart';

class VehicleProvider extends ChangeNotifier {
  final _dio = ApiClient().dio;
  final _weatherService = WeatherService();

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
    try {
      final payload = {
        'name': name.trim(),
        'category': category,
        'transmission': transmission,
        'seats': seats,
        'price_per_day': pricePerDay,
        'image_url': imageUrl.trim(),
        'location': location.trim(),
        'is_available': isAvailable,
      };
      if (id == null) {
        await _dio.post('/vehicles', data: payload);
      } else {
        await _dio.put('/vehicles/$id', data: payload);
      }
      await fetchVehicles(refresh: true);
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    }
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

