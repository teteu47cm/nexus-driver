import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class NexusNativeBridge {
  static const _channel = MethodChannel('com.nexus.nexus_driver/native');
  static const _offers = EventChannel('com.nexus.nexus_driver/offers');

  static Stream<Map<String, dynamic>>? _offerStream;
  static void Function()? _onOpenHistory;

  /// Native → Flutter (ex.: toque na notificação da última corrida).
  static void bindHostCallbacks({void Function()? onOpenHistory}) {
    _onOpenHistory = onOpenHistory;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openHistory') {
        _onOpenHistory?.call();
      }
    });
  }

  static Stream<Map<String, dynamic>> offerStream() {
    return _offerStream ??= _offers.receiveBroadcastStream().map((event) {
      if (event is Map) {
        return Map<String, dynamic>.from(event);
      }
      return <String, dynamic>{};
    });
  }

  static Future<bool> isCopilotRunning() async {
    try {
      return await _channel.invokeMethod<bool>('isCopilotRunning') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> startCopilot() async {
    try {
      return await _channel.invokeMethod<bool>('startCopilot') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// Plano/trial ativo? Sem isso o nativo não processa ofertas nem grava.
  static Future<void> setEntitled(bool entitled) async {
    try {
      await _channel.invokeMethod<void>('setEntitled', {'entitled': entitled});
    } on PlatformException catch (e) {
      debugPrint('setEntitled: $e');
    }
  }

  static Future<bool> stopCopilot() async {
    try {
      return await _channel.invokeMethod<bool>('stopCopilot') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> isAccessibilityEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('isAccessibilityEnabled') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod<void>('openAccessibilitySettings');
    } on PlatformException catch (e) {
      debugPrint('openAccessibilitySettings: $e');
    }
  }

  static Future<bool> canDrawOverlays() async {
    try {
      return await _channel.invokeMethod<bool>('canDrawOverlays') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> requestOverlayPermission() async {
    try {
      await _channel.invokeMethod<void>('requestOverlayPermission');
    } on PlatformException catch (e) {
      debugPrint('requestOverlayPermission: $e');
    }
  }

  static Future<void> setOverlayEnabled(bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setOverlayEnabled', {'enabled': enabled});
    } on PlatformException catch (e) {
      debugPrint('setOverlayEnabled: $e');
    }
  }

  static Future<void> setMonitoredPackages(List<String> packages) async {
    try {
      await _channel.invokeMethod<void>('setMonitoredPackages', packages);
    } on PlatformException catch (e) {
      debugPrint('setMonitoredPackages: $e');
    }
  }

  static Future<void> setPackageEnabled(String package, bool enabled) async {
    try {
      await _channel.invokeMethod<void>('setPackageEnabled', {
        'package': package,
        'enabled': enabled,
      });
    } on PlatformException catch (e) {
      debugPrint('setPackageEnabled: $e');
    }
  }

  static Future<void> setTargets({
    double? badPerKm,
    double? goodPerKm,
    double? badPerHour,
    double? goodPerHour,
    double? badRating,
    double? goodRating,
    double? fuelPerLiter,
    double? kmPerLiter,
    double? perKm,
    double? perHour,
  }) async {
    try {
      await _channel.invokeMethod<void>('setTargets', {
        if (badPerKm != null) 'badPerKm': badPerKm,
        if (goodPerKm != null) 'goodPerKm': goodPerKm else if (perKm != null) 'goodPerKm': perKm,
        if (badPerHour != null) 'badPerHour': badPerHour,
        if (goodPerHour != null)
          'goodPerHour': goodPerHour
        else if (perHour != null)
          'goodPerHour': perHour,
        if (badRating != null) 'badRating': badRating,
        if (goodRating != null) 'goodRating': goodRating,
        if (fuelPerLiter != null) 'fuelPerLiter': fuelPerLiter,
        if (kmPerLiter != null) 'kmPerLiter': kmPerLiter,
      });
    } on PlatformException catch (e) {
      debugPrint('setTargets: $e');
    }
  }

  static Future<void> setAppearance(Map<String, dynamic> appearance) async {
    try {
      await _channel.invokeMethod<void>('setAppearance', appearance);
    } on PlatformException catch (e) {
      debugPrint('setAppearance: $e');
    }
  }

  static Future<void> setFeatures(Map<String, dynamic> features) async {
    try {
      await _channel.invokeMethod<void>('setFeatures', features);
    } on PlatformException catch (e) {
      debugPrint('setFeatures: $e');
    }
  }

  static Future<void> showShortcutBubble() async {
    try {
      await _channel.invokeMethod<void>('showShortcutBubble');
    } on PlatformException catch (e) {
      debugPrint('showShortcutBubble: $e');
    }
  }

  static Future<void> hideShortcutBubble() async {
    try {
      await _channel.invokeMethod<void>('hideShortcutBubble');
    } on PlatformException catch (e) {
      debugPrint('hideShortcutBubble: $e');
    }
  }

  static Future<bool> isCameraRecording() async {
    try {
      return await _channel.invokeMethod<bool>('isCameraRecording') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<bool> hasCameraPermission() async {
    try {
      return await _channel.invokeMethod<bool>('hasCameraPermission') ?? false;
    } on PlatformException {
      return false;
    }
  }

  static Future<void> requestCameraPermission() async {
    try {
      await _channel.invokeMethod<void>('requestCameraPermission');
    } on PlatformException catch (e) {
      debugPrint('requestCameraPermission: $e');
    }
  }

  static Future<bool> startCameraRecord({bool front = true}) async {
    try {
      return await _channel.invokeMethod<bool>('startCameraRecord', {
            'front': front,
          }) ??
          false;
    } on PlatformException catch (e) {
      debugPrint('startCameraRecord: $e');
      return false;
    }
  }

  static Future<void> stopCameraRecord() async {
    try {
      await _channel.invokeMethod<void>('stopCameraRecord');
    } on PlatformException catch (e) {
      debugPrint('stopCameraRecord: $e');
    }
  }

  static Future<List<String>> listCameraVideos() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('listCameraVideos');
      return raw?.map((e) => e.toString()).toList() ?? const [];
    } on PlatformException {
      return const [];
    }
  }

  static Future<bool> openUrl(String url) async {
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
    } on PlatformException catch (e) {
      debugPrint('openUrl: $e');
      return false;
    }
  }

  static Future<bool> areNotificationsEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('areNotificationsEnabled') ?? true;
    } on PlatformException {
      return true;
    }
  }

  static Future<void> requestNotificationPermission() async {
    try {
      await _channel.invokeMethod<void>('requestNotificationPermission');
    } on PlatformException catch (e) {
      debugPrint('requestNotificationPermission: $e');
    }
  }

  static Future<void> notifyLastOffer(Map<String, dynamic> offer) async {
    try {
      await _channel.invokeMethod<void>('notifyLastOffer', offer);
    } on PlatformException catch (e) {
      debugPrint('notifyLastOffer: $e');
    }
  }

  static Future<void> notifyBillingReminder({
    required String title,
    required String body,
  }) async {
    try {
      await _channel.invokeMethod<void>('notifyBillingReminder', {
        'title': title,
        'body': body,
      });
    } on PlatformException catch (e) {
      debugPrint('notifyBillingReminder: $e');
    }
  }

  /// Lê pins/banner de dinâmica já visíveis (Uber/99).
  static Future<Map<String, dynamic>> readSurgeNow() async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('readSurgeNow');
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } on PlatformException catch (e) {
      debugPrint('readSurgeNow: $e');
    }
    return {'ok': false};
  }

  /// Preferências → [product] (ex. Uber Por Tempo / Black) → lê pins → restaura.
  static Future<Map<String, dynamic>> scanSurgeProduct({
    String product = 'Uber Por Tempo',
    bool restore = true,
  }) async {
    try {
      final raw = await _channel.invokeMethod<dynamic>('scanSurgeProduct', {
        'product': product,
        'restore': restore,
      });
      if (raw is Map) {
        return Map<String, dynamic>.from(raw);
      }
    } on PlatformException catch (e) {
      debugPrint('scanSurgeProduct: $e');
    }
    return {'ok': false};
  }
}
