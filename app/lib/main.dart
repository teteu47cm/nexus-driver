import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/router/app_router.dart';
import 'package:nexus_driver/screens/splash_screen.dart';
import 'package:nexus_driver/services/nexus_app_info.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_entitlement_service.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/services/nexus_telemetry_service.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _introPrefsKey = 'nexus_cinematic_intro_done_v1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Evita a barra de navegação do Android “comer” botões/labels.
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: NexusColors.surface,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarContrastEnforced: true,
    ),
  );

  final appState = NexusAppState();
  final auth = NexusAuthService();
  final entitlement = NexusEntitlementService();
  final prefs = await SharedPreferences.getInstance();
  // Apresentação cinematográfica só na 1ª abertura; depois entra direto.
  final showIntro = prefs.getBool(_introPrefsKey) != true;
  await Future.wait([
    appState.bootstrap(),
    auth.loadFromStorage(),
    NexusAppInfo.load(),
  ]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appState),
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: entitlement),
      ],
      child: NexusDriverApp(showIntro: showIntro),
    ),
  );
}

class NexusDriverApp extends StatefulWidget {
  const NexusDriverApp({super.key, this.showIntro = false});

  final bool showIntro;

  @override
  State<NexusDriverApp> createState() => _NexusDriverAppState();
}

class _NexusDriverAppState extends State<NexusDriverApp> {
  NexusTelemetryService? _telemetry;
  late bool _showSplash = widget.showIntro;
  GoRouter? _router;
  NexusAuthService? _boundAuth;
  bool _noticeOpen = false;
  bool _uiReadyFired = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final auth = context.watch<NexusAuthService>();
    final entitlement = context.read<NexusEntitlementService>();
    final appState = context.read<NexusAppState>();

    _telemetry ??= NexusTelemetryService(auth, entitlement: entitlement);
    _telemetry!.onStatus = (status) {
      _onEntitlementStatus(appState, entitlement, auth, status);
    };

    if (auth.isLoggedIn) {
      _telemetry!.start();
    } else {
      _telemetry!.stop();
      if (entitlement.checked || entitlement.banned || entitlement.planActive) {
        entitlement.clear();
        appState.toolsAllowed = true;
        appState.toolsBlockReason = null;
      }
    }
    if (_router == null || _boundAuth != auth) {
      _boundAuth = auth;
      _router = buildRouter(auth);
      NexusNativeBridge.bindHostCallbacks(
        onOpenHistory: () {
          _router?.go('/history');
        },
      );
    }
  }

  String? _lastShownNoticeId;

  Future<void> _onEntitlementStatus(
    NexusAppState appState,
    NexusEntitlementService entitlement,
    NexusAuthService auth,
    Map<String, dynamic> status,
  ) async {
    await appState.applyEntitlement(
      allowed: entitlement.toolsAllowed,
      reason: entitlement.blockReason,
    );

    final notice = entitlement.takeNotice();
    if (notice != null) {
      final id = notice['id']?.toString();
      // evita reabrir o mesmo aviso a cada heartbeat antes do ack
      if (id != null && id == _lastShownNoticeId && _noticeOpen) return;
      _lastShownNoticeId = id;
      await NexusNativeBridge.notifyBillingReminder(
        title: notice['title']?.toString() ?? 'Nexus',
        body: notice['message']?.toString() ?? 'Você tem um aviso do suporte.',
      );
      final shown = await _showServerNotice(
        notice,
        banned: entitlement.banned,
      );
      if (shown) {
        await _telemetry?.ackNotice(id);
        _lastShownNoticeId = null;
      }
    }

    if (entitlement.banned && auth.isLoggedIn) {
      await appState.forceDisableTools();
      await auth.logout();
    }
  }

  Future<bool> _showServerNotice(
    Map<String, dynamic> notice, {
    required bool banned,
  }) async {
    if (_noticeOpen) return false;

    BuildContext? nav = rootNavigatorKey.currentContext;
    if (nav == null) {
      // espera o navigator montar (evita perder o aviso)
      for (var i = 0; i < 20 && nav == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        nav = rootNavigatorKey.currentContext;
      }
    }
    if (nav == null) return false;

    _noticeOpen = true;
    final title = notice['title']?.toString() ?? 'Nexus';
    final message = notice['message']?.toString() ?? '';
    final type = notice['type']?.toString() ?? 'info';
    final showPlans = type == 'expired' ||
        type == 'reset' ||
        type == 'renewal' ||
        type == 'admin' ||
        type == 'grant';
    try {
      await showDialog<void>(
        context: nav,
        barrierDismissible: !banned,
        builder: (ctx) => AlertDialog(
          backgroundColor: NexusColors.surface,
          title: Text(title),
          content: Text(message),
          actions: [
            if (showPlans && !banned)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _router?.go('/plans');
                },
                child: const Text('Ver planos'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(banned ? 'Sair' : 'Ok'),
            ),
          ],
        ),
      );
      return true;
    } catch (e) {
      debugPrint('showServerNotice: $e');
      return false;
    } finally {
      _noticeOpen = false;
    }
  }

  @override
  void dispose() {
    _telemetry?.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showSplash) {
      return MaterialApp(
        title: 'Nexus Driver',
        debugShowCheckedModeBanner: false,
        theme: buildNexusTheme(),
        home: SplashScreen(
          onFinished: () async {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(_introPrefsKey, true);
            if (!mounted) return;
            setState(() => _showSplash = false);
            // Depois do engine/activity: republica a última corrida na barra
            WidgetsBinding.instance.addPostFrameCallback((_) {
              context.read<NexusAppState>().onUiReady();
            });
          },
        ),
      );
    }

    if (!_uiReadyFired) {
      _uiReadyFired = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<NexusAppState>().onUiReady();
      });
    }

    return MaterialApp.router(
      title: 'Nexus Driver',
      debugShowCheckedModeBanner: false,
      theme: buildNexusTheme(),
      routerConfig: _router ?? buildRouter(context.read<NexusAuthService>()),
    );
  }
}
