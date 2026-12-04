import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/services/nexus_telemetry_service.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class TutorialScreen extends StatefulWidget {
  const TutorialScreen({super.key});

  @override
  State<TutorialScreen> createState() => _TutorialScreenState();
}

class _TutorialScreenState extends State<TutorialScreen>
    with WidgetsBindingObserver {
  int step = 0;
  bool overlayOk = false;
  bool a11yOk = false;
  bool motorBusy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    // Re-checa sozinho enquanto o cliente está nas configurações do Android
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    }
  }

  Future<void> _refresh() async {
    final o = await NexusNativeBridge.canDrawOverlays();
    final a = await NexusNativeBridge.isAccessibilityEnabled();
    final running = await NexusNativeBridge.isCopilotRunning();
    if (!mounted) return;
    context.read<NexusAppState>().toggleCopilot(running);
    context.read<NexusAppState>().setAccessibilityGranted(a);
    setState(() {
      overlayOk = o;
      a11yOk = a;
    });
  }

  Future<void> _startMotor() async {
    setState(() => motorBusy = true);
    try {
      final ok = await NexusNativeBridge.startCopilot();
      if (!mounted) return;
      if (ok) {
        final auth = context.read<NexusAuthService>();
        context.read<NexusAppState>().toggleCopilot(true);
        NexusTelemetryService(auth).heartbeat(
          featureUse: true,
          meta: {'feature': 'copilot_on_tutorial'},
        );
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não ligou. Confira se as permissões dos passos 1 e 2 estão ativas.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => motorBusy = false);
      await _refresh();
    }
  }

  Future<void> _onPrimaryAction() async {
    switch (step) {
      case 0:
        await NexusNativeBridge.requestOverlayPermission();
        break;
      case 1:
        await NexusNativeBridge.openAccessibilitySettings();
        break;
      case 2:
        await _startMotor();
        break;
    }
    await _refresh();
  }

  Future<void> _tryAdvance() async {
    await _refresh();
    if (!mounted) return;
    final done = _stepDone(step);
    if (!done) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Ainda não está ativo. Aperte o botão azul grande e complete o passo.',
          ),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }
    if (step < 2) {
      setState(() => step++);
      return;
    }
    await context.read<NexusAppState>().completeTutorial();
    if (!mounted) return;
    context.go('/copilot');
  }

  bool _stepDone(int i) {
    final motor = context.read<NexusAppState>().copilotEnabled;
    return switch (i) {
      0 => overlayOk,
      1 => a11yOk,
      2 => motor,
      _ => false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final motorOn = context.watch<NexusAppState>().copilotEnabled;
    final steps = [
      _StepData(
        title: 'Permitir desenhar por cima',
        short: 'O cartão precisa aparecer em cima do Uber / 99.',
        done: overlayOk,
        cta: overlayOk ? 'Já está permitido ✓' : 'APERTE AQUI para autorizar',
        howTo: const [
          'Aperte o botão azul grande abaixo.',
          'Na tela do Android, ative a chave “Permitir” / “Permitir exibir sobre outros apps”.',
          'Volte para o Nexus — este passo fica verde sozinho.',
        ],
        tip: 'Procure o nome “Nexus Driver” e ligue o interruptor.',
        icon: Icons.picture_in_picture_alt_outlined,
      ),
      _StepData(
        title: 'Ativar Acessibilidade',
        short: 'Sem isso o Nexus não consegue ler a oferta na tela.',
        done: a11yOk,
        cta: a11yOk ? 'Acessibilidade ativa ✓' : 'APERTE AQUI e ligue o Nexus',
        howTo: const [
          'Aperte o botão azul grande abaixo.',
          'Em Acessibilidade → Serviços instalados / Apps baixados.',
          'Toque em “Nexus Driver”.',
          'Ligue o interruptor e confirme “Permitir”.',
          'Volte para o Nexus — o passo fica verde sozinho.',
        ],
        tip: 'Se não achar, use a lupa e digite: Nexus',
        icon: Icons.accessibility_new,
      ),
      _StepData(
        title: 'Ligar o Motor Nexus',
        short: 'O motor fica ligado com uma notificação permanente.',
        done: motorOn,
        cta: motorOn
            ? 'Motor ligado ✓'
            : (motorBusy ? 'Ligando…' : 'APERTE AQUI para ligar o motor'),
        howTo: const [
          'Aperte o botão azul grande abaixo — liga aqui mesmo.',
          'Se o Android pedir notificação, escolha “Permitir”.',
          'Quando ficar verde, aperte “Concluir”.',
        ],
        tip: 'Não precisa ir em outra tela. O botão liga o motor.',
        icon: Icons.bolt_rounded,
      ),
    ];

    final current = steps[step.clamp(0, steps.length - 1)];
    final canAdvance = current.done;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (step > 0) {
          setState(() => step--);
          return;
        }
        final leave = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: NexusColors.surface,
            title: const Text('Sair do tutorial?'),
            content: const Text(
              'Sem esses passos o copiloto não funciona. Melhor terminar agora.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Continuar tutorial'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Sair assim mesmo'),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          context.go('/');
        }
      },
      child: Scaffold(
        backgroundColor: NexusColors.surface,
        appBar: AppBar(
          title: const Text('Configuração obrigatória'),
          backgroundColor: Colors.transparent,
          automaticallyImplyLeading: false,
        ),
        body: SafeArea(
          minimum: const EdgeInsets.only(bottom: 12),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Passo ${step + 1} de ${steps.length} — faça na ordem',
                      style: const TextStyle(
                        color: NexusColors.textMuted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < steps.length; i++) ...[
                          if (i > 0)
                            Expanded(
                              child: Container(
                                height: 3,
                                color: steps[i - 1].done || step > i - 1
                                    ? NexusColors.neonGreen
                                    : NexusColors.border,
                              ),
                            ),
                          _StepDot(
                            index: i + 1,
                            active: step == i,
                            done: steps[i].done,
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  children: [
                    NexusGlassCard(
                      accent: current.done
                          ? NexusColors.neonGreen
                          : NexusColors.neonCyan,
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                current.icon,
                                size: 28,
                                color: current.done
                                    ? NexusColors.neonGreen
                                    : NexusColors.neonCyan,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  current.title,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              if (current.done)
                                const Icon(
                                  Icons.verified,
                                  color: NexusColors.neonGreen,
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            current.short,
                            style: const TextStyle(
                              color: NexusColors.textMuted,
                              height: 1.35,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'O que você deve fazer:',
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < current.howTo.length; i++)
                            _HowRow(
                              number: i + 1,
                              text: current.howTo[i],
                              highlight: i == 0 && !current.done,
                            ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: NexusColors.neonAmber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: NexusColors.neonAmber.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.lightbulb_outline,
                                  color: NexusColors.neonAmber,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    current.tip,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      height: 1.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (!current.done) ...[
                      const _PointHereBanner(),
                      const SizedBox(height: 10),
                    ],
                    _BigCtaButton(
                      label: current.cta,
                      done: current.done,
                      busy: step == 2 && motorBusy,
                      onPressed: current.done ? null : _onPrimaryAction,
                    ),
                    if (!current.done) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Não adianta apertar “Próximo” sem fazer isso. O botão só libera quando ficar verde.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: NexusColors.textMuted,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    if (step > 0)
                      OutlinedButton(
                        onPressed: () => setState(() => step--),
                        child: const Text('Voltar'),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: canAdvance ? _tryAdvance : null,
                      style: FilledButton.styleFrom(
                        backgroundColor: canAdvance
                            ? NexusColors.neonGreen
                            : NexusColors.border,
                        foregroundColor:
                            canAdvance ? Colors.black : NexusColors.textMuted,
                        disabledBackgroundColor: NexusColors.border,
                        disabledForegroundColor: NexusColors.textMuted,
                      ),
                      child: Text(
                        step < 2
                            ? (canAdvance
                                ? 'Próximo passo'
                                : 'Conclua o passo acima')
                            : (canAdvance ? 'Concluir' : 'Ligue o motor acima'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepData {
  const _StepData({
    required this.title,
    required this.short,
    required this.done,
    required this.cta,
    required this.howTo,
    required this.tip,
    required this.icon,
  });

  final String title;
  final String short;
  final bool done;
  final String cta;
  final List<String> howTo;
  final String tip;
  final IconData icon;
}

class _StepDot extends StatelessWidget {
  const _StepDot({
    required this.index,
    required this.active,
    required this.done,
  });

  final int index;
  final bool active;
  final bool done;

  @override
  Widget build(BuildContext context) {
    final bg = done
        ? NexusColors.neonGreen
        : active
            ? NexusColors.neonCyan
            : NexusColors.surfaceHigh;
    final fg = done || active ? Colors.black : NexusColors.textMuted;
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(
          color: active && !done ? NexusColors.neonCyan : Colors.transparent,
          width: 2,
        ),
      ),
      child: done
          ? const Icon(Icons.check, size: 16, color: Colors.black)
          : Text(
              '$index',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: fg,
              ),
            ),
    );
  }
}

class _HowRow extends StatelessWidget {
  const _HowRow({
    required this.number,
    required this.text,
    required this.highlight,
  });

  final int number;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: highlight
                  ? NexusColors.neonCyan
                  : NexusColors.surfaceHigh,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$number',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 12,
                color: highlight ? Colors.white : NexusColors.textMuted,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                height: 1.35,
                fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                color: highlight ? NexusColors.textPrimary : NexusColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PointHereBanner extends StatelessWidget {
  const _PointHereBanner();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.arrow_downward, color: NexusColors.neonCyan),
        const SizedBox(width: 6),
        Text(
          'APERTE O BOTÃO ABAIXO',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: NexusColors.neonCyan,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
        ),
        const SizedBox(width: 6),
        const Icon(Icons.arrow_downward, color: NexusColors.neonCyan),
      ],
    );
  }
}

class _BigCtaButton extends StatefulWidget {
  const _BigCtaButton({
    required this.label,
    required this.done,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool done;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  State<_BigCtaButton> createState() => _BigCtaButtonState();
}

class _BigCtaButtonState extends State<_BigCtaButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.done) {
      return FilledButton(
        onPressed: null,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(56),
          backgroundColor: NexusColors.neonGreen.withValues(alpha: 0.25),
          disabledBackgroundColor: NexusColors.neonGreen.withValues(alpha: 0.25),
          disabledForegroundColor: NexusColors.neonGreen,
        ),
        child: Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w800)),
      );
    }

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = 0.85 + (_pulse.value * 0.15);
        return Transform.scale(scale: t, child: child);
      },
      child: FilledButton(
        onPressed: widget.busy ? null : widget.onPressed,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(64),
          backgroundColor: NexusColors.neonCyan,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 16,
          ),
        ),
        child: widget.busy
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
              )
            : Text(widget.label, textAlign: TextAlign.center),
      ),
    );
  }
}
