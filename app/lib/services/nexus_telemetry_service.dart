import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:nexus_driver/config/api_config.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_entitlement_service.dart';

class NexusTelemetryService {
  NexusTelemetryService(this._auth, {this.entitlement});

  final NexusAuthService _auth;
  final NexusEntitlementService? entitlement;
  Timer? _timer;
  void Function(Map<String, dynamic> status)? onStatus;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_auth.token != null) 'Authorization': 'Bearer ${_auth.token}',
      };

  void start() {
    _timer?.cancel();
    if (!_auth.isLoggedIn) return;
    heartbeat(appOpen: true);
    // 12s pra ban/aviso do admin chegar rápido no celular
    _timer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (_auth.isLoggedIn) heartbeat();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<Map<String, dynamic>?> heartbeat({
    bool appOpen = false,
    bool featureUse = false,
    Map<String, dynamic>? meta,
  }) async {
    if (!_auth.isLoggedIn) return null;
    try {
      final res = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/v1/telemetry/heartbeat'),
        headers: _headers,
        body: jsonEncode({
          'appOpen': appOpen,
          'featureUse': featureUse,
          'deviceInfo': {'platform': defaultTargetPlatform.name},
          if (meta != null) 'meta': meta,
        }),
      );
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      if (body.containsKey('planActive') ||
          body.containsKey('banned') ||
          body.containsKey('notice')) {
        entitlement?.applyServerStatus(body);
        onStatus?.call(body);
      }
      if (res.statusCode == 403 && body['banned'] == true) {
        return body;
      }
      if (!res.ok && res.statusCode != 403) {
        debugPrint('heartbeat HTTP ${res.statusCode}');
      }
      return body;
    } catch (e) {
      debugPrint('heartbeat: $e');
      return null;
    }
  }

  Future<void> ackNotice(String? noticeId) async {
    if (!_auth.isLoggedIn) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/v1/telemetry/notice-ack'),
        headers: _headers,
        body: jsonEncode({'id': noticeId}),
      );
    } catch (e) {
      debugPrint('ackNotice: $e');
    }
  }

  Future<void> reportError({
    required String message,
    String? screen,
    String? stack,
    Map<String, dynamic>? meta,
  }) async {
    if (!_auth.isLoggedIn) return;
    try {
      await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/v1/telemetry/error'),
        headers: _headers,
        body: jsonEncode({
          'message': message,
          'screen': screen,
          'stack': stack,
          'meta': meta,
        }),
      );
    } catch (e) {
      debugPrint('reportError: $e');
    }
  }
}

extension on http.Response {
  bool get ok => statusCode >= 200 && statusCode < 300;
}
