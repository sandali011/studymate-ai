import 'dart:convert';
import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiService {
  static const String _envUrl = String.fromEnvironment('API_URL');
  static String get baseUrl {
    if (_envUrl.isNotEmpty) return _envUrl;
    if (kDebugMode) {
      return kIsWeb ? 'http://127.0.0.1:8000' : 'http://10.0.2.2:8000';
    }
    return 'https://studymate-ai-api.vercel.app';
  }

  static Future<void> saveToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('jwt_token', token);
  }

  static Future<String?> getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('jwt_token');
  }

  static Future<String> getUserInitial() async {
    final name = await getUserDisplayName();
    return name.isNotEmpty ? name[0].toUpperCase() : 'U';
  }

  static Future<String> getUserDisplayName() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString('user_name')?.trim() ?? '';
    if (savedName.isNotEmpty) {
      return savedName.split(RegExp(r'\s+')).first;
    }
    final email = prefs.getString('user_email')?.trim() ?? '';
    if (email.contains('@')) {
      final raw = email.split('@').first.replaceAll(RegExp(r'[._0-9]+'), ' ').trim();
      if (raw.isNotEmpty) {
        final first = raw.split(RegExp(r'\s+')).first;
        return first[0].toUpperCase() + first.substring(1);
      }
    }
    return 'Learner';
  }

  static Future<bool> getThemeIsDark() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('theme_is_dark') ?? false;
  }

  static Future<void> setThemeIsDark(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('theme_is_dark', value);
  }

  static Future<bool> verifySession() async {
    final token = await getToken();
    if (token == null) return false;
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/auth/me'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final fullName = (data['full_name'] ?? '').toString().trim();
        if (fullName.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_name', fullName);
        }
        return true;
      }
      if (res.statusCode == 401) {
        await logout();
        return false;
      }
      return true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('user_name');
    await prefs.remove('user_email');
  }

  static Future<Map<String, String>> _authHeaders({bool json = false}) async {
    final token = await getToken();
    return {
      if (json) 'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  // --- AUTH ---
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
      if (res.statusCode == 201) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_name', fullName);
        await prefs.setString('user_email', email);
        return null;
      }
      try {
        final data = jsonDecode(res.body);
        return data['detail']?.toString() ?? 'Registration failed';
      } catch (_) {
        return 'Something went wrong. Please try again.';
      }
    } catch (_) {
      return 'Unable to connect. Please try again.';
    }
  }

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
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_email', email);
        final fullName = (data['full_name'] ?? '').toString().trim();
        if (fullName.isNotEmpty) {
          await prefs.setString('user_name', fullName);
        }
        return null;
      }
      try {
        final data = jsonDecode(res.body);
        return data['detail']?.toString() ?? 'Login failed';
      } catch (_) {
        return 'Something went wrong. Please try again.';
      }
    } catch (_) {
      return 'Unable to connect. Please try again.';
    }
  }

  // --- SUBJECTS ---
  static Future<List<dynamic>> getSubjects() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/subjects/'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) return jsonDecode(res.body);
    } catch (_) {}
    return [];
  }

  static Future<Map<String, dynamic>?> createSubject(String name) async {
    try {
      final res = await http.post(
        Uri.parse('$baseUrl/subjects/'),
        headers: await _authHeaders(json: true),
        body: jsonEncode({'name': name}),
      );
      if (res.statusCode == 201) return jsonDecode(res.body);
      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> deleteSubject(int id) async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/subjects/$id'),
        headers: await _authHeaders(),
      );
      return res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  // --- DOCUMENTS (PDF UPLOAD) ---
  static Future<List<dynamic>> getDocuments(int subjectId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/subjects/$subjectId/documents/'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) return jsonDecode(res.body);
    } catch (_) {}
    return [];
  }

  static Future<String?> uploadPdf(
    int subjectId,
    String filename,
    List<int> bytes,
  ) async {
    try {
      final token = await getToken();
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/subjects/$subjectId/documents/'),
      );
      request.headers['Authorization'] = 'Bearer $token';
      request.files.add(
        http.MultipartFile.fromBytes('file', bytes, filename: filename),
      );
      final streamed = await request.send();
      final res = await http.Response.fromStream(streamed);
      if (res.statusCode == 201) return null;
      try {
        final data = jsonDecode(res.body);
        return data['detail']?.toString() ?? 'Upload failed';
      } catch (_) {
        return 'Could not upload PDF.';
      }
    } catch (_) {
      return 'Unable to upload PDF. Please try again.';
    }
  }

  static Future<bool> deleteDocument(int subjectId, int documentId) async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/subjects/$subjectId/documents/$documentId'),
        headers: await _authHeaders(),
      );
      return res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  // --- AI CHAT & SUMMARY ---
  static Future<List<dynamic>> getMessages(int subjectId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/subjects/$subjectId/messages'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) return jsonDecode(res.body);
    } catch (_) {}
    return [];
  }

  static Future<bool> clearMessages(int subjectId) async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/subjects/$subjectId/messages'),
        headers: await _authHeaders(),
      );
      return res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  static Future<Map<String, dynamic>?> sendMessage(
    int subjectId,
    String question, {
    List<int>? documentIds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/subjects/$subjectId/chat'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'question': question,
        if (documentIds != null && documentIds.isNotEmpty)
          'document_ids': documentIds,
      }),
    );
    if (res.statusCode == 200) return jsonDecode(res.body);
    try {
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Chat failed');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Failed to get AI response');
    }
  }

  static Future<String> getSummary(
    int subjectId, {
    List<int>? documentIds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/subjects/$subjectId/summary'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (documentIds != null && documentIds.isNotEmpty)
          'document_ids': documentIds,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body)['summary'] ?? '';
    }
    try {
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Summary failed');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Failed to generate summary');
    }
  }

  // --- QUIZ & ESSAY PRACTICE ---
  static Future<List<dynamic>> generateMcqQuiz(
    int subjectId, {
    List<int>? documentIds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/subjects/$subjectId/quiz/mcq'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (documentIds != null && documentIds.isNotEmpty)
          'document_ids': documentIds,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body)['questions'] ?? [];
    }
    try {
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Failed to generate quiz');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Failed to generate quiz');
    }
  }

  static Future<List<dynamic>> generateEssayQuestions(
    int subjectId, {
    List<int>? documentIds,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/subjects/$subjectId/quiz/essay'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        if (documentIds != null && documentIds.isNotEmpty)
          'document_ids': documentIds,
      }),
    );
    if (res.statusCode == 200) {
      return jsonDecode(res.body)['questions'] ?? [];
    }
    try {
      final data = jsonDecode(res.body);
      throw Exception(data['detail'] ?? 'Failed to generate essay questions');
    } catch (e) {
      if (e is Exception) rethrow;
      throw Exception('Failed to generate essay questions');
    }
  }

  static Future<Map<String, dynamic>> gradeEssay(
    int subjectId,
    String question,
    String modelAnswer,
    String userAnswer,
  ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/subjects/$subjectId/quiz/grade-essay'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'question': question,
        'model_answer': modelAnswer,
        'user_answer': userAnswer,
      }),
    );
    if (res.statusCode == 200) return jsonDecode(res.body);
    throw Exception('Failed to grade answer');
  }

  static Future<void> saveScore(
    int subjectId,
    String quizType,
    int score,
    int total,
  ) async {
    try {
      await http.post(
        Uri.parse('$baseUrl/subjects/$subjectId/quiz/score'),
        headers: await _authHeaders(json: true),
        body: jsonEncode({
          'quiz_type': quizType,
          'score': score,
          'total': total,
        }),
      );
    } catch (_) {}
  }

  static Future<List<dynamic>> getScores(int subjectId) async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/subjects/$subjectId/quiz/scores'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) return jsonDecode(res.body);
    } catch (_) {}
    return [];
  }

  static Future<List<dynamic>> getAllScores() async {
    try {
      final res = await http.get(
        Uri.parse('$baseUrl/quiz/scores'),
        headers: await _authHeaders(),
      );
      if (res.statusCode == 200) return jsonDecode(res.body);
    } catch (_) {}
    return [];
  }

  static Future<bool> clearSubjectScores(int subjectId) async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/subjects/$subjectId/quiz/scores'),
        headers: await _authHeaders(),
      );
      return res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> clearAllScores() async {
    try {
      final res = await http.delete(
        Uri.parse('$baseUrl/quiz/scores'),
        headers: await _authHeaders(),
      );
      return res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }
}
