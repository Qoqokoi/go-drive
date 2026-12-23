import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class StorageService {
  static const _secure = FlutterSecureStorage();
  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user_json';
  static const _vehiclesCacheKey = 'vehicles_cache_json';

  static Future<void> saveToken(String token) =>
      _secure.write(key: _tokenKey, value: token);

  static Future<String?> getToken() => _secure.read(key: _tokenKey);

  static Future<void> saveUserJson(String userJson) =>
      _secure.write(key: _userKey, value: userJson);

  static Future<String?> getUserJson() => _secure.read(key: _userKey);

  static Future<void> clearAuth() async {
    await _secure.delete(key: _tokenKey);
    await _secure.delete(key: _userKey);
  }

  static Future<void> saveVehiclesCache(String jsonStr) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_vehiclesCacheKey, jsonStr);
  }

  static Future<String?> getVehiclesCache() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_vehiclesCacheKey);
  }
}
