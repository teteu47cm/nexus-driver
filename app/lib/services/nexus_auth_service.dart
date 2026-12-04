import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:nexus_driver/config/api_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NexusUser {
  NexusUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.clientIp,
  });

  final String id;
  final String name;
  final String email;
  final String? phone;
  final String? clientIp;

  factory NexusUser.fromJson(Map<String, dynamic> json) {
    return NexusUser(
      id: json['id'] as String,
      name: json['name'] as String,
      email: json['email'] as String,
      phone: json['phone'] as String?,
      clientIp: json['clientIp'] as String?,
    );
  }
}

class NexusAuthService extends ChangeNotifier {
  static const _tokenKey = 'nexus_auth_token';
  static const _userKey = 'nexus_user_json';

  String? _token;
  NexusUser? _user;
  String? _lastError;

  String? get token => _token;
  NexusUser? get user => _user;
  bool get isLoggedIn => _token != null && _user != null;
  String? get lastError => _lastError;

  Future<void> loadFromStorage() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString(_tokenKey);
    final raw = prefs.getString(_userKey);
    if (raw != null) {
      _user = NexusUser.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    }
    notifyListeners();
  }

  Future<bool> register({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    _lastError = null;
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/register');
    try {
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'name': name,
          'email': email,
          'phone': phone,
          'password': password,
          'deviceInfo': {
            'platform': defaultTargetPlatform.name,
          },
        }),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        _lastError = body['error']?.toString() ?? 'Erro no cadastro';
        notifyListeners();
        return false;
      }
      await _persistSession(body);
      return true;
    } catch (e) {
      _lastError = 'Sem conexão com a API (${ApiConfig.baseUrl})';
      notifyListeners();
      return false;
    }
  }

  Future<bool> login({
    required String email,
    required String password,
  }) async {
    _lastError = null;
    final uri = Uri.parse('${ApiConfig.baseUrl}/api/v1/auth/login');
    try {
      final res = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'email': email, 'password': password}),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode >= 400) {
        _lastError = body['error']?.toString() ?? 'Erro no login';
        notifyListeners();
        return false;
      }
      await _persistSession(body);
      return true;
    } catch (e) {
      _lastError = 'Sem conexão com a API';
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    _token = null;
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    notifyListeners();
  }

  Future<void> _persistSession(Map<String, dynamic> body) async {
    _token = body['token'] as String?;
    final userJson = body['user'] as Map<String, dynamic>?;
    final clientIp = body['clientIp'] as String?;
    if (userJson != null) {
      if (clientIp != null) userJson['clientIp'] = clientIp;
      _user = NexusUser.fromJson(userJson);
    }
    final prefs = await SharedPreferences.getInstance();
    if (_token != null) await prefs.setString(_tokenKey, _token!);
    if (_user != null) {
      await prefs.setString(_userKey, jsonEncode(userJson));
    }
    notifyListeners();
  }
}
