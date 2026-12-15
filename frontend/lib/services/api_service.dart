import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  //  local backend URL of chrome web
  static const String baseUrl = 'http://127.0.0.1:8000';

  // 1. JWT Token saved phone storage /local
  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
  }

  // 2. get saved token
  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  // 3. call to register Api
  static Future<String?> register(
    String fullName,
    String email,
    String password,
  ) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'full_name': fullName,
          'email': email,
          'password': password,
        }),
      );

      if (res.statusCode == 201) return null; // Success
      try {
        final data = jsonDecode(res.body);
        return data['detail']?.toString() ?? 'Registration failed';
      } catch (_) {
        return 'Something went wrong. Please try again.';
      }
    } catch (e) {
      return 'Unable to connect. Please try again.';
    }
  }

  // 4. Logout (Token එක delete කරනවා)
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
  }

  // 5. Login API එකට call කරලා Token එක save කරනවා
  static Future<String?> login(String email, String password) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        await saveToken(data['access_token']);
        return null; // Login හරි!
      }
      try {
        final data = jsonDecode(res.body);
        return data['detail']?.toString() ?? 'Login failed';
      } catch (_) {
        return 'Something went wrong. Please try again.';
      }
    } catch (e) {
      return 'Unable to connect. Please try again.';
    }
  }
}
