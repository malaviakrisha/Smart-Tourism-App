import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:hive_flutter/hive_flutter.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

class BackendAuthService {
  final Box _cacheBox = Hive.box('itineraries_cache');
  final String _backendUrl = "http://127.0.0.1:7860"; // FastAPI backend URL
  
  static final BackendAuthService instance = BackendAuthService._internal();
  BackendAuthService._internal();

  /// 🔹 GET BACKEND TOKEN
  /// Returns the cached backend JWT. If not present or expired, exchanges a new one.
  Future<String?> getBackendToken() async {
    final String? cachedToken = _cacheBox.get('backend_jwt');
    if (cachedToken != null) {
      // Check expiration locally if possible, or assume valid and refresh on 401
      return cachedToken;
    }
    
    // Attempt Token Exchange
    return await refreshBackendToken();
  }

  /// 🔹 REFRESH / EXCHANGE TOKEN
  /// Forces a new exchange of Firebase ID Token for a server-signed JWT token.
  Future<String?> refreshBackendToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await clearToken();
      return null;
    }

    try {
      final firebaseToken = await user.getIdToken(true); // Force refresh firebase token
      
      final response = await http.post(
        Uri.parse("$_backendUrl/api/v1/auth/login"),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'firebase_token': firebaseToken}),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final String? token = data['token'];
        if (token != null) {
          await _cacheBox.put('backend_jwt', token);
          return token;
        }
      }
    } catch (e) {
      debugPrint("Failed to exchange Firebase token for backend JWT: $e");
    }
    
    // Fallback: return what we have (even if null)
    return _cacheBox.get('backend_jwt');
  }

  /// 🔹 GET AUTHENTICATED HEADERS
  /// Builds standard headers injected with the backend server-signed JWT.
  Future<Map<String, String>> getAuthHeaders() async {
    final token = await getBackendToken();
    if (token != null) {
      return {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };
    }
    
    // Fallback to Firebase token directly (our backend supports it as fallback)
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final fbToken = await user.getIdToken();
      return {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $fbToken',
      };
    }
    
    return {
      'Content-Type': 'application/json',
    };
  }

  /// 🔹 LOGOUT BACKEND
  /// Informs the backend of session invalidation to blacklist the active JWT.
  Future<void> logout() async {
    final token = _cacheBox.get('backend_jwt');
    if (token != null) {
      try {
        await http.post(
          Uri.parse("$_backendUrl/api/v1/auth/logout"),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
        ).timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    await clearToken();
  }

  /// 🔹 CLEAR LOCAL STORE
  Future<void> clearToken() async {
    await _cacheBox.delete('backend_jwt');
  }
}
