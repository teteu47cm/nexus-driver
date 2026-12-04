import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:nexus_driver/config/api_config.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';

class NexusPlan {
  NexusPlan({
    required this.id,
    required this.name,
    required this.days,
    required this.amount,
    required this.description,
    this.badge,
    this.isFree = false,
    this.isTrial = false,
  });

  final String id;
  final String name;
  final int days;
  final double amount;
  final String description;
  final String? badge;
  final bool isFree;
  final bool isTrial;

  factory NexusPlan.fromJson(Map<String, dynamic> j) => NexusPlan(
        id: j['id'] as String,
        name: j['name'] as String,
        days: (j['days'] as num).toInt(),
        amount: (j['amount'] as num).toDouble(),
        description: j['description'] as String? ?? '',
        badge: j['badge'] as String?,
        isFree: j['isFree'] == true || (j['amount'] as num?)?.toDouble() == 0,
        isTrial: j['isTrial'] == true,
      );
}

class NexusPixPayment {
  NexusPixPayment({
    required this.transactionId,
    required this.amount,
    required this.status,
    this.copyPaste,
    this.qrCodeBase64,
    this.qrcodeUrl,
    this.planId,
  });

  final String transactionId;
  final double amount;
  final String status;
  final String? copyPaste;
  final String? qrCodeBase64;
  final String? qrcodeUrl;
  final String? planId;

  factory NexusPixPayment.fromJson(Map<String, dynamic> j) => NexusPixPayment(
        transactionId: j['transactionId'] as String,
        amount: (j['amount'] as num).toDouble(),
        status: j['status'] as String? ?? 'PENDENTE',
        copyPaste: j['copyPaste'] as String?,
        qrCodeBase64: j['qrCodeBase64'] as String?,
        qrcodeUrl: j['qrcodeUrl'] as String?,
        planId: j['planId'] as String?,
      );
}

class NexusPaymentService {
  NexusPaymentService(this._auth);

  final NexusAuthService _auth;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_auth.token != null) 'Authorization': 'Bearer ${_auth.token}',
      };

  Future<List<NexusPlan>> fetchPlans() async {
    final res = await http.get(Uri.parse('${ApiConfig.baseUrl}/api/v1/plans'));
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (body['plans'] as List<dynamic>? ?? [])
        .map((e) => NexusPlan.fromJson(e as Map<String, dynamic>))
        .toList();
    return list;
  }

  Future<Map<String, dynamic>?> fetchSubscription() async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/subscription'),
      headers: _headers,
    );
    if (res.statusCode >= 400) return null;
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> startTrial() async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/subscription/trial'),
      headers: _headers,
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(body['error']?.toString() ?? 'Falha no teste grátis');
    }
    return body;
  }

  Future<Map<String, dynamic>> createPix({
    required String planId,
    required String payerDocument,
    String? payerName,
    String? couponCode,
  }) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/payments/pix'),
      headers: _headers,
      body: jsonEncode({
        'planId': planId,
        'payerDocument': payerDocument,
        if (payerName != null) 'payerName': payerName,
        if (couponCode != null && couponCode.trim().isNotEmpty)
          'couponCode': couponCode.trim(),
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(body['error']?.toString() ?? 'Falha ao gerar PIX');
    }
    return body;
  }

  Future<Map<String, dynamic>> checkStatus(String transactionId) async {
    final res = await http.get(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/payments/$transactionId/status'),
      headers: _headers,
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(body['error']?.toString() ?? 'Falha ao consultar');
    }
    return body;
  }

  Future<Map<String, dynamic>> redeemLicenseKey(String code) async {
    final res = await http.post(
      Uri.parse('${ApiConfig.baseUrl}/api/v1/license/redeem'),
      headers: _headers,
      body: jsonEncode({'code': code.trim()}),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode >= 400) {
      throw Exception(body['error']?.toString() ?? 'Falha ao resgatar key');
    }
    return body;
  }
}
