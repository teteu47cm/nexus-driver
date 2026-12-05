import 'package:flutter/foundation.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';

abstract final class NexusSupport {
  static const developerName = 'Matheus Alencar de Araújo';

  /// WhatsApp suporte — bate com cadastro backend `51981816401`.
  static const phoneE164 = '5551981816401';

  static const phoneDisplay = '(51) 98181-6401';

  static Future<void> openWhatsApp({String? presetMessage}) async {
    final text = Uri.encodeComponent(
      presetMessage ?? 'Olá! Preciso de suporte no Nexus Driver.',
    );
    final url = 'https://wa.me/$phoneE164?text=$text';
    try {
      final ok = await NexusNativeBridge.openUrl(url);
      if (!ok) debugPrint('WhatsApp open failed: $url');
    } catch (e) {
      debugPrint('WhatsApp open error: $e');
    }
  }
}
