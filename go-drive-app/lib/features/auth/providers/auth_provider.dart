import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../core/api/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  final _dio = ApiClient().dio;

  static const int _maxImageBytes = 2 * 1024 * 1024;

  UserModel? _user;
  Uint8List? _avatarBytes;
  bool _avatarLoading = false;
  List<UserModel> _users = [];
  final Set<int> _busyUserIds = {};
  bool _isLoading = false;
  bool _isUpdatingProfile = false;
  bool _isLoadingUsers = false;
  bool _isInitialized = false;
  String? _error;

  UserModel? get user => _user;
  Uint8List? get avatarBytes => _avatarBytes;
  List<UserModel> get users => _users;
  bool get isAuthenticated => _user != null;
  bool get isLoading => _isLoading;
  bool get isUpdatingProfile => _isUpdatingProfile;
  bool get isLoadingUsers => _isLoadingUsers;
  bool get isInitialized => _isInitialized;
  String? get error => _error;

  bool isUserBusy(int userId) => _busyUserIds.contains(userId);

  Future<String?> _validateImageFile(File file, String label) async {
    final lower = file.path.toLowerCase();
    final validExt = lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp');
    if (!validExt) {
      return 'Format $label harus .jpg, .png, atau .webp';
    }
    final sizeBytes = await file.length();
    if (sizeBytes > _maxImageBytes) {
      return 'Ukuran $label maksimal 2 MB';
    }
    return null;
  }

  Future<void> _saveUser(Map<String, dynamic> userMap) async {
    _user = UserModel.fromJson(userMap);
    await StorageService.saveUserJson(jsonEncode(userMap));
  }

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

    if (_user != null) {
      await refreshProfile();
    }
  }

  Future<void> refreshProfile() async {
    try {
      final res = await _dio.get('/auth/me');
      final userMap = res.data['user'] as Map<String, dynamic>?;
      if (userMap != null) {
        await _saveUser(userMap);
        notifyListeners();
        if (_user!.hasAvatar && _avatarBytes == null) {
          await loadMyAvatar();
        } else if (!_user!.hasAvatar && _avatarBytes != null) {
          _avatarBytes = null;
          notifyListeners();
        }
      }
    } catch (_) {
      // Pertahankan cache lokal saat offline
    }
  }

  Future<void> loadMyAvatar({bool force = false}) async {
    final current = _user;
    if (current == null || !current.hasAvatar) return;
    if (_avatarLoading) return;
    if (!force && _avatarBytes != null) return;

    _avatarLoading = true;
    try {
      final bytes = await fetchAvatarBytes(current.id);
      if (bytes != null && _user?.id == current.id) {
        _avatarBytes = bytes;
        notifyListeners();
      }
    } finally {
      _avatarLoading = false;
    }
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
      _avatarBytes = null;
      await StorageService.saveToken(token);
      await _saveUser(userMap);
      _isLoading = false;
      notifyListeners();

      if (_user!.hasAvatar) {
        loadMyAvatar(force: true);
      }
      return true;
    } catch (e) {
      _error = ApiClient.parseError(e);
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> register(
    String name,
    String email,
    String password, {
    String phone = '',
    File? identityPhoto,
  }) async {
    if (identityPhoto != null) {
      final invalid = await _validateImageFile(identityPhoto, 'foto identitas');
      if (invalid != null) {
        _error = invalid;
        notifyListeners();
        return false;
      }
    }

    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      if (identityPhoto != null || phone.trim().isNotEmpty) {
        final fields = <String, dynamic>{
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'phone': phone.trim(),
        };
        if (identityPhoto != null) {
          fields['identity_photo'] = await MultipartFile.fromFile(
            identityPhoto.path,
            filename: identityPhoto.path.split(Platform.pathSeparator).last,
          );
        }
        await _dio.post('/auth/register', data: FormData.fromMap(fields));
      } else {
        await _dio.post('/auth/register', data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
        });
      }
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

  Future<String?> updateProfile({
    required String name,
    required String phone,
    File? avatarFile,
    File? identityFile,
  }) async {
    if (avatarFile != null) {
      final invalid = await _validateImageFile(avatarFile, 'foto profil');
      if (invalid != null) return invalid;
    }
    if (identityFile != null) {
      final invalid = await _validateImageFile(identityFile, 'foto identitas');
      if (invalid != null) return invalid;
    }

    _isUpdatingProfile = true;
    notifyListeners();

    try {
      final meRes = await _dio.put('/auth/me', data: {
        'name': name.trim(),
        'phone': phone.trim(),
      });
      final userMap = meRes.data['user'] as Map<String, dynamic>?;
      if (userMap != null) {
        await _saveUser(userMap);
      }

      if (avatarFile != null) {
        try {
          final formData = FormData.fromMap({
            'avatar': await MultipartFile.fromFile(
              avatarFile.path,
              filename: avatarFile.path.split(Platform.pathSeparator).last,
            ),
          });
          final avRes = await _dio.post('/auth/me/avatar', data: formData);
          final updatedUser = avRes.data['user'] as Map<String, dynamic>?;
          if (updatedUser != null) {
            await _saveUser(updatedUser);
          }
          _avatarBytes = await avatarFile.readAsBytes();
        } catch (e) {
          return 'Data profil tersimpan, tetapi foto profil gagal diunggah: ${ApiClient.parseError(e)}';
        }
      }

      if (identityFile != null) {
        try {
          final formData = FormData.fromMap({
            'identity_photo': await MultipartFile.fromFile(
              identityFile.path,
              filename: identityFile.path.split(Platform.pathSeparator).last,
            ),
          });
          final idRes = await _dio.post('/auth/me/identity', data: formData);
          final updatedUser = idRes.data['user'] as Map<String, dynamic>?;
          if (updatedUser != null) {
            await _saveUser(updatedUser);
          }
        } catch (e) {
          return 'Data profil tersimpan, tetapi foto KTP/SIM gagal diunggah: ${ApiClient.parseError(e)}';
        }
      }

      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _isUpdatingProfile = false;
      notifyListeners();
    }
  }

  Future<void> fetchUsers() async {
    _isLoadingUsers = true;
    notifyListeners();
    try {
      final res = await _dio.get('/users');
      final List raw = res.data['data'] ?? [];
      _users = raw.map((e) => UserModel.fromJson(e)).toList();
    } catch (e) {
      _error = ApiClient.parseError(e);
    } finally {
      _isLoadingUsers = false;
      notifyListeners();
    }
  }

  Future<String?> verifyUser(int userId, String status) async {
    if (_busyUserIds.contains(userId)) {
      return 'Sedang memproses akun ini.';
    }
    _busyUserIds.add(userId);
    notifyListeners();
    try {
      await _dio.put('/users/$userId/verify', data: {'status': status});
      await fetchUsers();
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _busyUserIds.remove(userId);
      notifyListeners();
    }
  }

  Future<String?> deleteUser(int userId) async {
    if (_busyUserIds.contains(userId)) {
      return 'Sedang memproses penghapusan akun ini.';
    }
    _busyUserIds.add(userId);
    notifyListeners();
    try {
      await _dio.delete('/users/$userId');
      _users.removeWhere((u) => u.id == userId);
      return null;
    } catch (e) {
      return ApiClient.parseError(e);
    } finally {
      _busyUserIds.remove(userId);
      notifyListeners();
    }
  }

  Future<Uint8List?> fetchIdentityPhotoBytes(int userId) async {
    try {
      final res = await _dio.get<List<int>>(
        '/users/$userId/identity',
        options: Options(responseType: ResponseType.bytes),
      );
      if (res.data == null) return null;
      return Uint8List.fromList(res.data!);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> fetchAvatarBytes(int userId) async {
    try {
      final res = await _dio.get<List<int>>(
        '/users/$userId/avatar',
        options: Options(responseType: ResponseType.bytes),
      );
      if (res.data == null) return null;
      return Uint8List.fromList(res.data!);
    } catch (_) {
      return null;
    }
  }

  Future<void> logout() async {
    await StorageService.clearAuth();
    _user = null;
    _avatarBytes = null;
    _users = [];
    _busyUserIds.clear();
    notifyListeners();
  }
}
