import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  final _dio = ApiClient().dio;

  UserModel? _user;
  bool _isLoading = false;
  bool _isInitialized = false;
  String? _error;

  UserModel? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  Future<void> checkSession() async {
    final token = await StorageService.getToken();
    final savedUser = await StorageService.getUserJson();
    if (token != null && savedUser != null) {
      try {
        _user = UserModel.fromJson(jsonDecode(savedUser));
      } catch (_) {
        await StorageService.clearAuth();
      }
    }
    _isInitialized = true;
    notifyListeners();
  }

  Future<bool> login(String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final res = await _dio.post('/auth/login', data: {
        'email': email.trim(),
        'password': password,
      });
      final token = res.data['token'] as String;
      final userMap = res.data['user'] as Map<String, dynamic>;
      _user = UserModel.fromJson(userMap);

      await StorageService.saveToken(token);
      await StorageService.saveUserJson(jsonEncode(userMap));
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ApiClient.parseError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register(String name, String email, String password) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      await _dio.post('/auth/register', data: {
        'name': name.trim(),
        'email': email.trim(),
        'password': password,
      });
      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      _error = ApiClient.parseError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    await StorageService.clearAuth();
    _user = null;
    notifyListeners();
  }
}
