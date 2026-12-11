import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';
import '../core/api_client.dart';
import '../core/constants.dart';
import '../core/storage_service.dart';
import '../models/models.dart';

/// Authentication Provider managing JWT sessions & native biometric unlock
class AuthProvider extends ChangeNotifier {
  final ApiClient _apiClient;
  final StorageService _storage;
  final LocalAuthentication _localAuth = LocalAuthentication();

  UserModel? _currentUser;
  bool _isLoading = false;
  String? _errorMessage;
  final bool _biometricEnabled = !kIsWeb;
  bool _isSessionValidated = false;

  AuthProvider(this._apiClient, this._storage) {
    _loadPersistedUser();
  }

  ApiClient get apiClient => _apiClient;
  StorageService get storage => _storage;
  UserModel? get currentUser => _currentUser;
  bool get isAuthenticated => _currentUser != null && _storage.getToken() != null && _isSessionValidated;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get biometricEnabled => _biometricEnabled;
  bool get supportsBiometrics => !kIsWeb;

  Future<void> updateBaseUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      await _storage.clearCustomApiUrl();
      _apiClient.updateBaseUrl(AppConstants.resolveDefaultApiBaseUrl());
    } else {
      await _storage.setCustomApiUrl(trimmed);
      _apiClient.updateBaseUrl(trimmed);
    }
    notifyListeners();
  }

  Future<void> updateServerUrl(String url) => updateBaseUrl(url);

  /// Clear current session so user can authenticate as a different role/account
  Future<void> switchAccount() async {
    await logout();
  }

  void _loadPersistedUser() {
    _currentUser = _storage.getUser();
    _isSessionValidated = false;
    notifyListeners();
  }

  /// Validate the stored token against the backend using genuine JWT verification.
  Future<bool> validateSession() async {
    final token = _storage.getToken();
    if (token == null || _currentUser == null) {
      _isSessionValidated = false;
      return false;
    }

    try {
      final response = await _apiClient.get(AppConstants.authMe);
      if (response.success && response.statusCode == 200) {
        _isSessionValidated = true;
        notifyListeners();
        return true;
      }

      if (response.statusCode == 401) {
        final refreshed = await _apiClient.tryRefreshToken();
        if (refreshed) {
          _isSessionValidated = true;
          notifyListeners();
          return true;
        }

        await _clearStaleAuth();
        return false;
      }

      if (response.statusCode == 0 && !kIsWeb) {
        // Offline mobile session preservation when backend is unreachable
        _isSessionValidated = true;
        notifyListeners();
        return true;
      }

      return false;
    } catch (_) {
      if (!kIsWeb) {
        _isSessionValidated = true;
        notifyListeners();
        return true;
      }
      return false;
    }
  }

  Future<void> _clearStaleAuth() async {
    _currentUser = null;
    _isSessionValidated = false;
    await _storage.clearAuth();
    notifyListeners();
  }

  /// Email + Password Login against PostgreSQL database
  Future<bool> login({
    required String officialId,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _apiClient.post(
        AppConstants.authLogin,
        body: {
          'email': officialId.trim(),
          'password': password,
        },
      );

      if (response.success && response.data != null) {
        final token = response.data!['access_token'] ?? response.data!['token'];
        final refreshToken = response.data!['refresh_token'];
        final userData = response.data!['user'];

        if (token != null && userData != null && userData is Map<String, dynamic>) {
          _currentUser = UserModel.fromJson(userData, token: token);
          await _storage.saveToken(token);
          if (refreshToken != null) {
            await _storage.saveRefreshToken(refreshToken);
          }
          await _storage.saveUser(_currentUser!);
          _isSessionValidated = true;
          _isLoading = false;
          notifyListeners();
          return true;
        }
      }

      _errorMessage = response.message ?? 'Invalid credentials or authentication error.';
      _isLoading = false;
      notifyListeners();
      return false;
    } catch (e) {
      _errorMessage = 'Authentication error: ${e.toString()}';
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  /// Native Biometric Hardware Quick Unlock (Fingerprint / Face ID; disabled on Web)
  Future<bool> unlockWithBiometrics() async {
    if (kIsWeb) {
      _errorMessage = 'Biometric hardware unlock is not available on Web browsers.';
      notifyListeners();
      return false;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    final token = _storage.getToken();
    if (token == null || _currentUser == null) {
      _errorMessage = 'Please log in with your credentials first before using biometric unlock.';
      _isLoading = false;
      notifyListeners();
      return false;
    }

    try {
      final bool canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final bool canAuthenticate = canAuthenticateWithBiometrics || await _localAuth.isDeviceSupported();

      if (!canAuthenticate) {
        _errorMessage = 'Biometric hardware sensor unavailable on this device.';
        _isLoading = false;
        notifyListeners();
        return false;
      }

      final bool didAuthenticate = await _localAuth.authenticate(
        localizedReason: 'Scan fingerprint or Face ID to unlock Project PARAKH',
        options: const AuthenticationOptions(
          biometricOnly: true,
          useErrorDialogs: true,
          stickyAuth: true,
        ),
      );

      if (didAuthenticate) {
        final isValid = await validateSession();
        if (!isValid) {
          _errorMessage = 'Session expired. Please log in with your credentials again.';
          _isLoading = false;
          notifyListeners();
          return false;
        }
        _isLoading = false;
        notifyListeners();
        return true;
      }
    } catch (e) {
      _errorMessage = 'Biometric authentication failed: ${e.toString()}';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  /// Logout
  Future<void> logout() async {
    _currentUser = null;
    _isSessionValidated = false;
    await _storage.clearAuth();
    notifyListeners();
  }
}
