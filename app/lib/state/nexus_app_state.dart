import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NexusAppState extends ChangeNotifier {
  static const _prefsKey = 'nexus_app_state_v2';

  bool copilotEnabled = false;
  bool overlayEnabled = true;
  bool accessibilityGranted = false;
  bool loaded = false;
  bool tutorialDone = false;

  /// false = trial/plano acabou ou ban — motor/câmera/overlay não ligam.
  bool toolsAllowed = true;
  String? toolsBlockReason;

  // Dual thresholds (ruim / bom)
  double badPerKm = 2.45;
  double goodPerKm = 2.85;
  double badPerHour = 50;
  double goodPerHour = 65;
  double badRating = 4.70;
  double goodRating = 4.90;

  // Legacy aliases used by older UI
  double get targetPerKm => goodPerKm;
  double get targetPerHour => goodPerHour;

  double fuelPerLiter = 5.89;
  double kmPerLiter = 10.0; // consumo médio km/L
  double weeklyFuelCost = 420;
  double monthlyGoal = 6500;
  double monthlyCosts = 1863;

  // Overlay appearance
  String overlayPosition = 'top'; // top | left | center | right
  String overlayTheme = 'semaforo'; // claro | escuro | semaforo
  double overlayOpacity = 1.0;
  double overlayFontSize = 13;
  int overlayDurationSec = 6;
  String floatingSize = 'grande'; // pequeno | medio | grande
  List<String> metricOrder = [
    'perKm',
    'perHour',
    'rating',
    'profit',
  ];
  bool colorBlindMode = false;

  // Features
  bool voiceEnabled = false;
  bool autoScreenshot = false;
  bool passengerMessageEnabled = true;
  String passengerMessage = 'ola, estou a caminho';
  bool mapsNotification = true;

  int tripsToday = 0;
  double profitToday = 0;

  final List<NexusTripOffer> history = [];

  final Map<String, bool> monitoredApps = {
    'com.ubercab.driver': true,
    'com.ubermoto.driver': false,
    'com.ubereats.driver': false,
    'com.app99.driver': true,
    'com.app99.food.driver': false,
    'sinet.startup.inDriver': false,
    'com.ifood.driver.app': false,
  };

  static const appLabels = {
    'com.ubercab.driver': 'Uber',
    'com.ubermoto.driver': 'Uber Moto',
    'com.ubereats.driver': 'Uber Delivery',
    'com.app99.driver': '99',
    'com.app99.food.driver': '99 Food',
    'sinet.startup.inDriver': 'InDrive',
    'com.ifood.driver.app': 'iFood',
  };

  StreamSubscription<Map<String, dynamic>>? _offerSub;

  double get monthlyRemaining =>
      (monthlyGoal - monthlyCosts).clamp(0, double.infinity);
  double get monthlyProgress =>
      monthlyGoal <= 0 ? 0 : ((monthlyGoal - monthlyCosts) / monthlyGoal * 100);

  Future<void> bootstrap() async {
    await load();
    await syncNative();
    _offerSub?.cancel();
    _offerSub = NexusNativeBridge.offerStream().listen(ingestNativeOffer);
    loaded = true;
    notifyListeners();
  }

  /// Chamar depois que a Activity/FlutterEngine estiver pronta (pós-splash).
  Future<void> onUiReady() async {
    await NexusNativeBridge.requestNotificationPermission();
    await refreshLastOfferNotification();
  }

  /// Mantém na barra só a última corrida do histórico.
  Future<void> refreshLastOfferNotification() async {
    if (history.isEmpty) return;
    final o = history.first;
    await NexusNativeBridge.notifyLastOffer({
      'appName': o.appName,
      'value': o.value,
      'perKm': o.perKm,
      'verdict': o.verdict.name,
      'pickup': o.pickup,
      'destination': o.destination,
      'distanceKm': o.distanceKm,
      'minutes': o.minutes,
      'rating': o.rating,
      'passengerTrips': o.passengerTrips,
    });
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey) ?? prefs.getString('nexus_app_state_v1');
    if (raw == null) return;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      badPerKm = (j['badPerKm'] as num?)?.toDouble() ??
          ((j['targetPerKm'] as num?)?.toDouble() ?? badPerKm) * 0.86;
      goodPerKm =
          (j['goodPerKm'] as num?)?.toDouble() ??
          (j['targetPerKm'] as num?)?.toDouble() ??
          goodPerKm;
      badPerHour = (j['badPerHour'] as num?)?.toDouble() ??
          ((j['targetPerHour'] as num?)?.toDouble() ?? badPerHour) * 0.77;
      goodPerHour =
          (j['goodPerHour'] as num?)?.toDouble() ??
          (j['targetPerHour'] as num?)?.toDouble() ??
          goodPerHour;
      badRating = (j['badRating'] as num?)?.toDouble() ?? badRating;
      goodRating = (j['goodRating'] as num?)?.toDouble() ?? goodRating;
      fuelPerLiter = (j['fuelPerLiter'] as num?)?.toDouble() ?? fuelPerLiter;
      kmPerLiter = (j['kmPerLiter'] as num?)?.toDouble() ?? kmPerLiter;
      weeklyFuelCost =
          (j['weeklyFuelCost'] as num?)?.toDouble() ?? weeklyFuelCost;
      monthlyGoal = (j['monthlyGoal'] as num?)?.toDouble() ?? monthlyGoal;
      monthlyCosts = (j['monthlyCosts'] as num?)?.toDouble() ?? monthlyCosts;
      overlayEnabled = j['overlayEnabled'] != false;
      overlayPosition = j['overlayPosition']?.toString() ?? overlayPosition;
      overlayTheme = j['overlayTheme']?.toString() ?? overlayTheme;
      overlayOpacity =
          (j['overlayOpacity'] as num?)?.toDouble() ?? overlayOpacity;
      overlayFontSize =
          (j['overlayFontSize'] as num?)?.toDouble() ?? overlayFontSize;
      overlayDurationSec =
          (j['overlayDurationSec'] as num?)?.toInt() ?? overlayDurationSec;
      floatingSize = j['floatingSize']?.toString() ?? floatingSize;
      colorBlindMode = j['colorBlindMode'] == true;
      voiceEnabled = j['voiceEnabled'] == true;
      autoScreenshot = j['autoScreenshot'] == true;
      passengerMessageEnabled = j['passengerMessageEnabled'] != false;
      passengerMessage =
          j['passengerMessage']?.toString() ?? passengerMessage;
      mapsNotification = j['mapsNotification'] != false;
      tutorialDone = j['tutorialDone'] == true;
      final metrics = j['metricOrder'];
      if (metrics is List && metrics.isNotEmpty) {
        metricOrder = metrics.map((e) => e.toString()).toList();
        // Migra ordem antiga → padrão GigU (R$/Km, R$/Hora, Nota, Lucro)
        final oldDefault = metricOrder.join(',') ==
            'value,perKm,distance,rating,perHour,time';
        if (oldDefault ||
            (metricOrder.contains('value') &&
                metricOrder.contains('distance') &&
                metricOrder.contains('time'))) {
          metricOrder = ['perKm', 'perHour', 'rating', 'profit'];
        }
      }
      final apps = j['monitoredApps'];
      if (apps is Map) {
        for (final e in apps.entries) {
          monitoredApps[e.key.toString()] = e.value == true;
        }
      }
      history
        ..clear()
        ..addAll(
          ((j['history'] as List?) ?? const [])
              .whereType<Map>()
              .map((e) => NexusTripOffer.fromJson(Map<String, dynamic>.from(e))),
        );
      _recomputeToday();
    } catch (e) {
      debugPrint('NexusAppState.load: $e');
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefsKey,
      jsonEncode({
        'badPerKm': badPerKm,
        'goodPerKm': goodPerKm,
        'badPerHour': badPerHour,
        'goodPerHour': goodPerHour,
        'badRating': badRating,
        'goodRating': goodRating,
        'fuelPerLiter': fuelPerLiter,
        'kmPerLiter': kmPerLiter,
        'weeklyFuelCost': weeklyFuelCost,
        'monthlyGoal': monthlyGoal,
        'monthlyCosts': monthlyCosts,
        'overlayEnabled': overlayEnabled,
        'overlayPosition': overlayPosition,
        'overlayTheme': overlayTheme,
        'overlayOpacity': overlayOpacity,
        'overlayFontSize': overlayFontSize,
        'overlayDurationSec': overlayDurationSec,
        'floatingSize': floatingSize,
        'metricOrder': metricOrder,
        'colorBlindMode': colorBlindMode,
        'voiceEnabled': voiceEnabled,
        'autoScreenshot': autoScreenshot,
        'passengerMessageEnabled': passengerMessageEnabled,
        'passengerMessage': passengerMessage,
        'mapsNotification': mapsNotification,
        'tutorialDone': tutorialDone,
        'monitoredApps': monitoredApps,
        'history': history.take(200).map((e) => e.toJson()).toList(),
      }),
    );
  }

  Future<void> syncNative() async {
    final pkgs = monitoredApps.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();
    await NexusNativeBridge.setMonitoredPackages(pkgs);
    await NexusNativeBridge.setTargets(
      badPerKm: badPerKm,
      goodPerKm: goodPerKm,
      badPerHour: badPerHour,
      goodPerHour: goodPerHour,
      badRating: badRating,
      goodRating: goodRating,
      fuelPerLiter: fuelPerLiter,
      kmPerLiter: kmPerLiter,
    );
    await NexusNativeBridge.setOverlayEnabled(overlayEnabled);
    await NexusNativeBridge.setAppearance({
      'position': overlayPosition,
      'theme': overlayTheme,
      'opacity': overlayOpacity,
      'fontSize': overlayFontSize,
      'durationSec': overlayDurationSec,
      'floatingSize': floatingSize,
      'metrics': metricOrder,
      'colorBlind': colorBlindMode,
    });
    await NexusNativeBridge.setFeatures({
      'voice': voiceEnabled,
      'autoScreenshot': autoScreenshot,
      'passengerMessageEnabled': passengerMessageEnabled,
      'passengerMessage': passengerMessage,
      'mapsNotification': mapsNotification,
    });
  }

  void setAccessibilityGranted(bool value) {
    accessibilityGranted = value;
    notifyListeners();
  }

  void toggleCopilot(bool value) {
    copilotEnabled = value;
    notifyListeners();
  }

  /// Aplica ban/plano do servidor: desliga tudo se não tiver direito.
  Future<void> applyEntitlement({
    required bool allowed,
    String? reason,
  }) async {
    final changed = toolsAllowed != allowed || toolsBlockReason != reason;
    toolsAllowed = allowed;
    toolsBlockReason = allowed ? null : reason;
    await NexusNativeBridge.setEntitled(allowed);
    if (!allowed) {
      await forceDisableTools();
    }
    if (changed) notifyListeners();
  }

  Future<void> forceDisableTools() async {
    await NexusNativeBridge.stopCameraRecord();
    await NexusNativeBridge.hideShortcutBubble();
    if (copilotEnabled) {
      await NexusNativeBridge.stopCopilot();
      copilotEnabled = false;
      await save();
      notifyListeners();
    } else {
      await NexusNativeBridge.stopCopilot();
    }
  }

  /// Resultado ao ligar/desligar o motor de verdade (nativo + UI).
  /// [missing] = 'accessibility' | 'overlay' | 'subscription' quando falta permissão/plano.
  Future<({bool ok, String? missing})> setCopilotRunning(bool enabled) async {
    if (!enabled) {
      final ok = await NexusNativeBridge.stopCopilot();
      await NexusNativeBridge.hideShortcutBubble();
      copilotEnabled = false;
      await save();
      notifyListeners();
      return (ok: ok, missing: null);
    }

    if (!toolsAllowed) {
      notifyListeners();
      return (ok: false, missing: 'subscription');
    }

    final a11y = await NexusNativeBridge.isAccessibilityEnabled();
    final overlay = await NexusNativeBridge.canDrawOverlays();
    accessibilityGranted = a11y;
    if (!a11y) {
      notifyListeners();
      return (ok: false, missing: 'accessibility');
    }
    if (!overlay) {
      notifyListeners();
      return (ok: false, missing: 'overlay');
    }

    // Garante cartão ligado no nativo
    overlayEnabled = true;
    await NexusNativeBridge.setOverlayEnabled(true);

    final ok = await NexusNativeBridge.startCopilot();
    if (ok) {
      copilotEnabled = true;
      await NexusNativeBridge.showShortcutBubble();
      await save();
    }
    notifyListeners();
    return (ok: ok, missing: null);
  }

  Future<void> syncCopilotFromNative() async {
    final running = await NexusNativeBridge.isCopilotRunning();
    final a11y = await NexusNativeBridge.isAccessibilityEnabled();
    copilotEnabled = running;
    accessibilityGranted = a11y;
    notifyListeners();
  }

  Future<void> setOverlay(bool value) async {
    overlayEnabled = value;
    await NexusNativeBridge.setOverlayEnabled(value);
    await save();
    notifyListeners();
  }

  Future<void> setAppEnabled(String package, bool enabled) async {
    monitoredApps[package] = enabled;
    await NexusNativeBridge.setPackageEnabled(package, enabled);
    await save();
    notifyListeners();
  }

  Future<void> updateTargets({
    double? badKm,
    double? goodKm,
    double? badHour,
    double? goodHour,
    double? badRate,
    double? goodRate,
  }) async {
    if (badKm != null) badPerKm = badKm;
    if (goodKm != null) goodPerKm = goodKm;
    if (badHour != null) badPerHour = badHour;
    if (goodHour != null) goodPerHour = goodHour;
    if (badRate != null) badRating = badRate;
    if (goodRate != null) goodRating = goodRate;
    await syncNative();
    await save();
    notifyListeners();
  }

  Future<void> updateMonthly({double? goal, double? costs}) async {
    if (goal != null) monthlyGoal = goal;
    if (costs != null) monthlyCosts = costs;
    await save();
    notifyListeners();
  }

  Future<void> updateFuel({double? literPrice, double? consumption}) async {
    if (literPrice != null) fuelPerLiter = literPrice.clamp(3.0, 15.0);
    if (consumption != null) kmPerLiter = consumption.clamp(4.0, 25.0);
    await syncNative();
    await save();
    notifyListeners();
  }

  /// Lucro estimado com gasolina: valor − (km ÷ km/L × R$/L).
  double profitFor(NexusTripOffer o) {
    if (kmPerLiter <= 0) return o.value;
    final fuelCost = (o.distanceKm / kmPerLiter) * fuelPerLiter;
    return o.value - fuelCost;
  }

  double fuelCostFor(NexusTripOffer o) {
    if (kmPerLiter <= 0) return 0;
    return (o.distanceKm / kmPerLiter) * fuelPerLiter;
  }

  Future<void> updateAppearance(Map<String, dynamic> patch) async {
    if (patch['position'] != null) overlayPosition = patch['position'] as String;
    if (patch['theme'] != null) overlayTheme = patch['theme'] as String;
    if (patch['opacity'] != null) {
      overlayOpacity = (patch['opacity'] as num).toDouble();
    }
    if (patch['fontSize'] != null) {
      overlayFontSize = (patch['fontSize'] as num).toDouble();
    }
    if (patch['durationSec'] != null) {
      overlayDurationSec = (patch['durationSec'] as num).toInt();
    }
    if (patch['floatingSize'] != null) {
      floatingSize = patch['floatingSize'] as String;
    }
    if (patch['metrics'] is List) {
      metricOrder =
          (patch['metrics'] as List).map((e) => e.toString()).toList();
    }
    if (patch['colorBlind'] != null) {
      colorBlindMode = patch['colorBlind'] == true;
    }
    await syncNative();
    await save();
    notifyListeners();
  }

  Future<void> updateFeatures({
    bool? voice,
    bool? screenshot,
    bool? passengerMsg,
    String? message,
    bool? mapsNotif,
  }) async {
    if (voice != null) voiceEnabled = voice;
    if (screenshot != null) autoScreenshot = screenshot;
    if (passengerMsg != null) passengerMessageEnabled = passengerMsg;
    if (message != null) passengerMessage = message;
    if (mapsNotif != null) mapsNotification = mapsNotif;
    await syncNative();
    await save();
    notifyListeners();
  }

  Future<void> completeTutorial() async {
    tutorialDone = true;
    await save();
    notifyListeners();
  }

  void ingestNativeOffer(Map<String, dynamic> raw) {
    if (raw.isEmpty) return;
    final offer = NexusTripOffer.fromNative(raw);
    if (history.isNotEmpty && history.first.fingerprint == offer.fingerprint) {
      return;
    }
    history.insert(0, offer);
    if (history.length > 200) {
      history.removeRange(200, history.length);
    }
    _recomputeToday();
    save();
    notifyListeners();
    // Native já posta; reforça via Flutter caso a11y tenha falhado na permissão
    refreshLastOfferNotification();
  }

  Future<void> removeOffer(String id) async {
    history.removeWhere((o) => o.id == id);
    _recomputeToday();
    await save();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    history.clear();
    _recomputeToday();
    await save();
    notifyListeners();
  }

  void addDemoOffer() {
    final samples = <Map<String, dynamic>>[
      {
        'value': 13.54,
        'km': 7.4,
        'min': 20,
        'rating': 4.93,
        'pickup': 'Praça Araújo Guerra, Sarandi',
        'dest': 'Rua João Jacob Tagliassuchi, 25',
      },
      {
        'value': 25.72,
        'km': 19.5,
        'min': 43,
        'rating': 4.97,
        'pickup': 'Av. Assis Brasil, Porto Alegre',
        'dest': 'RS-040, Viamão',
      },
      {
        'value': 24.42,
        'km': 17.3,
        'min': 36,
        'rating': 4.95,
        'pickup': 'Shopping Iguatemi, Porto Alegre',
        'dest': 'Centro, Viamão',
      },
    ];
    final s = samples[history.length % samples.length];
    final value = (s['value'] as num).toDouble();
    final km = (s['km'] as num).toDouble();
    final minutes = (s['min'] as num).toInt();
    final rating = (s['rating'] as num).toDouble();
    final offer = NexusTripOffer(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      fingerprint: 'demo-${DateTime.now().millisecondsSinceEpoch}',
      appName: 'Uber',
      appPackage: 'com.ubercab.driver',
      value: value,
      distanceKm: km,
      minutes: minutes,
      rating: rating,
      pickup: s['pickup'] as String,
      destination: s['dest'] as String,
      verdict: verdictFor(value / km, (value / minutes) * 60, rating),
      createdAt: DateTime.now(),
    );
    history.insert(0, offer);
    _recomputeToday();
    save();
    notifyListeners();
  }

  TripVerdict verdictFor(double perKm, double perHour, double rating) {
    var score = 0;
    if (perKm >= goodPerKm) {
      score += 2;
    } else if (perKm >= badPerKm) {
      score += 1;
    }
    if (perHour >= goodPerHour) {
      score += 2;
    } else if (perHour >= badPerHour) {
      score += 1;
    }
    if (rating >= goodRating) {
      score += 1;
    } else if (rating > 0 && rating < badRating) {
      score -= 1;
    }
    if (score >= 4) return TripVerdict.good;
    if (score >= 2) return TripVerdict.avg;
    return TripVerdict.bad;
  }

  List<double> chartSpots() {
    final today = history.where(_isToday).toList().reversed.toList();
    if (today.isEmpty) return const [0, 0, 0, 0, 0, 0, 0];
    final spots = <double>[];
    var acc = 0.0;
    for (final o in today.take(12)) {
      acc += o.estimatedProfit;
      spots.add(double.parse(acc.toStringAsFixed(2)));
    }
    while (spots.length < 2) {
      spots.insert(0, 0);
    }
    return spots;
  }

  void _recomputeToday() {
    final todays = history.where(_isToday);
    tripsToday = todays.length;
    profitToday = todays.fold(0.0, (s, o) => s + profitFor(o));
  }

  bool _isToday(NexusTripOffer o) {
    final n = DateTime.now();
    return o.createdAt.year == n.year &&
        o.createdAt.month == n.month &&
        o.createdAt.day == n.day;
  }

  @override
  void dispose() {
    _offerSub?.cancel();
    super.dispose();
  }
}

enum TripVerdict { good, avg, bad }

class NexusTripOffer {
  NexusTripOffer({
    required this.id,
    required this.fingerprint,
    required this.appName,
    required this.appPackage,
    required this.value,
    required this.distanceKm,
    required this.minutes,
    required this.rating,
    this.passengerTrips = 0,
    required this.verdict,
    required this.createdAt,
    this.pickup,
    this.destination,
  });

  final String id;
  final String fingerprint;
  final String appName;
  final String appPackage;
  final double value;
  final double distanceKm;
  final int minutes;
  final double rating;
  final int passengerTrips;
  final TripVerdict verdict;
  final DateTime createdAt;
  final String? pickup;
  final String? destination;

  double get perKm => distanceKm > 0 ? value / distanceKm : 0;
  double get perHour => minutes > 0 ? (value / minutes) * 60 : 0;
  /// Fallback sem estado de combustível (preferir [NexusAppState.profitFor]).
  double get estimatedProfit => value * 0.72;
  double get profitPct => value > 0 ? (estimatedProfit / value) * 100 : 0;
  bool get isLongTrip => distanceKm >= 15 || minutes >= 40;

  Map<String, dynamic> toJson() => {
        'id': id,
        'fingerprint': fingerprint,
        'appName': appName,
        'appPackage': appPackage,
        'value': value,
        'distanceKm': distanceKm,
        'minutes': minutes,
        'rating': rating,
        'passengerTrips': passengerTrips,
        'verdict': verdict.name,
        'createdAt': createdAt.toIso8601String(),
        'pickup': pickup,
        'destination': destination,
      };

  factory NexusTripOffer.fromJson(Map<String, dynamic> j) {
    return NexusTripOffer(
      id: j['id']?.toString() ?? '',
      fingerprint: j['fingerprint']?.toString() ?? j['id']?.toString() ?? '',
      appName: j['appName']?.toString() ?? 'App',
      appPackage: j['appPackage']?.toString() ?? '',
      value: (j['value'] as num?)?.toDouble() ?? 0,
      distanceKm: (j['distanceKm'] as num?)?.toDouble() ?? 0,
      minutes: (j['minutes'] as num?)?.toInt() ?? 0,
      rating: (j['rating'] as num?)?.toDouble() ?? 0,
      passengerTrips: (j['passengerTrips'] as num?)?.toInt() ?? 0,
      pickup: j['pickup']?.toString(),
      destination: j['destination']?.toString(),
      verdict: TripVerdict.values.firstWhere(
        (v) => v.name == j['verdict'],
        orElse: () => TripVerdict.avg,
      ),
      createdAt:
          DateTime.tryParse(j['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  String get ratingLabel {
    if (rating <= 0) return '—';
    if (passengerTrips > 0) {
      return '${rating.toStringAsFixed(2)} ($passengerTrips)';
    }
    return rating.toStringAsFixed(2);
  }

  factory NexusTripOffer.fromNative(Map<String, dynamic> j) {
    final verdictName = j['verdict']?.toString() ?? 'avg';
    return NexusTripOffer(
      id: j['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      fingerprint: j['id']?.toString() ?? '',
      appName: j['appName']?.toString() ?? 'App',
      appPackage: j['appPackage']?.toString() ?? '',
      value: (j['value'] as num?)?.toDouble() ?? 0,
      distanceKm: (j['distanceKm'] as num?)?.toDouble() ?? 0,
      minutes: (j['minutes'] as num?)?.toInt() ?? 0,
      rating: (j['rating'] as num?)?.toDouble() ?? 0,
      passengerTrips: (j['passengerTrips'] as num?)?.toInt() ?? 0,
      pickup: j['pickup']?.toString(),
      destination: j['destination']?.toString(),
      verdict: TripVerdict.values.firstWhere(
        (v) => v.name == verdictName,
        orElse: () => TripVerdict.avg,
      ),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (j['ts'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
