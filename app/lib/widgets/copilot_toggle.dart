import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_entitlement_service.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/services/nexus_telemetry_service.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:provider/provider.dart';

/// Liga/desliga o motor de verdade (um só caminho pra Início e Copiloto).
Future<void> toggleCopilotMotor(BuildContext context, {required bool enable}) async {
  final state = context.read<NexusAppState>();
  final result = await state.setCopilotRunning(enable);
  if (!context.mounted) return;

  if (result.ok) {
    if (enable) {
      final auth = context.read<NexusAuthService>();
      final entitlement = context.read<NexusEntitlementService>();
      NexusTelemetryService(auth, entitlement: entitlement).heartbeat(
        featureUse: true,
        meta: {'feature': 'copilot_on'},
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Copiloto ligado — abra Uber/99 e espere uma oferta'),
        ),
      );
    }
    return;
  }

  if (result.missing == 'subscription') {
    final msg = state.toolsBlockReason ??
        'Sem plano ativo. Assine ou aguarde liberação do suporte.';
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NexusColors.surface,
        title: const Text('Ferramentas bloqueadas'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Ok'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Ver planos'),
          ),
        ],
      ),
    );
    if (go == true && context.mounted) context.go('/plans');
    return;
  }

  if (result.missing == 'accessibility') {
    final go = await _askPermission(
      context,
      title: 'Falta acessibilidade',
      message:
          'Sem isso o Nexus não lê a oferta na tela. Deseja ativar agora?',
    );
    if (go == true && context.mounted) {
      await NexusNativeBridge.openAccessibilitySettings();
    }
    return;
  }

  if (result.missing == 'overlay') {
    final go = await _askPermission(
      context,
      title: 'Falta permissão de sobrepor',
      message:
          'Pra mostrar o card em cima do Uber/99, precisa permitir desenhar sobre outros apps. Ativar agora?',
    );
    if (go == true && context.mounted) {
      await NexusNativeBridge.requestOverlayPermission();
    }
  }
}

Future<bool?> _askPermission(
  BuildContext context, {
  required String title,
  required String message,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: NexusColors.surface,
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Agora não'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Sim, ativar'),
        ),
      ],
    ),
  );
}
