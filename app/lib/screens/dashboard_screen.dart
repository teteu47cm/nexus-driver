import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_entitlement_service.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/services/nexus_payment_service.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/copilot_toggle.dart';
import 'package:provider/provider.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _sub;
  bool _subLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSub();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await context.read<NexusAppState>().syncCopilotFromNative();
      if (mounted) await _maybeTutorial();
    });
  }

  /// Só abre o tutorial se faltar permissão de verdade.
  /// Se overlay + acessibilidade já estão OK, marca tutorial como feito e não pede de novo.
  Future<void> _maybeTutorial() async {
    final app = context.read<NexusAppState>();
    final overlay = await NexusNativeBridge.canDrawOverlays();
    final a11y = await NexusNativeBridge.isAccessibilityEnabled();
    if (!mounted) return;
    app.setAccessibilityGranted(a11y);

    if (overlay && a11y) {
      if (!app.tutorialDone) {
        await app.completeTutorial();
      }
      return;
    }

    if (!app.tutorialDone && mounted) {
      context.push('/tutorial');
    }
  }

  Future<void> _loadSub() async {
    try {
      final sub = await NexusPaymentService(context.read<NexusAuthService>())
          .fetchSubscription();
      if (!mounted) return;
      if (sub != null) {
        context.read<NexusEntitlementService>().applyServerStatus(sub);
        await context.read<NexusAppState>().applyEntitlement(
              allowed: context.read<NexusEntitlementService>().toolsAllowed,
              reason: context.read<NexusEntitlementService>().blockReason,
            );
      }
      if (!mounted) return;
      setState(() {
        _sub = sub;
        _subLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _subLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NexusAppState>();
    final auth = context.watch<NexusAuthService>();
    final entitlement = context.watch<NexusEntitlementService>();
    final money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
    final spots = state.chartSpots();
    final subMap = entitlement.subscription ??
        _sub?['subscription'] as Map<String, dynamic>?;
    final active =
        entitlement.checked ? entitlement.planActive : (_sub?['active'] == true);
    final firstName = (auth.user?.name ?? 'Motorista').split(' ').first;
    final on = state.copilotEnabled;

    return ListView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
      children: [
        // ——— Hero: marca + status ———
        Text(
          'NEXUS',
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontSize: 40,
                letterSpacing: 4,
                height: 1,
              ),
        )
            .animate()
            .fadeIn(duration: 450.ms)
            .slideY(begin: 0.12, end: 0, duration: 500.ms, curve: Curves.easeOutCubic),
        const SizedBox(height: 6),
        Text(
          !state.toolsAllowed
              ? 'Olá, $firstName — plano inativo'
              : on
                  ? 'Olá, $firstName — copiloto ligado'
                  : 'Olá, $firstName — pronto pra rua',
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: NexusColors.textMuted,
              ),
        ).animate().fadeIn(delay: 120.ms, duration: 400.ms),
        const SizedBox(height: 28),

        // CTA principal: ligar motor
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => toggleCopilotMotor(context, enable: !on),
            borderRadius: BorderRadius.circular(20),
            child: Ink(
              height: 108,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: on
                      ? [
                          NexusColors.accent.withValues(alpha: 0.28),
                          NexusColors.surfaceHigh,
                        ]
                      : [
                          NexusColors.surfaceHigh,
                          NexusColors.surface,
                        ],
                ),
                border: Border.all(
                  color: on
                      ? NexusColors.accent.withValues(alpha: 0.55)
                      : NexusColors.border,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            on ? 'Copiloto ligado' : 'Copiloto desligado',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            on
                                ? 'Toca pra pausar o cálculo das ofertas'
                                : 'Toca pra analisar ofertas em tempo real',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: on
                            ? NexusColors.accent
                            : NexusColors.border.withValues(alpha: 0.5),
                      ),
                      child: Icon(
                        on ? Icons.bolt_rounded : Icons.power_settings_new_rounded,
                        color: on ? const Color(0xFF04110F) : NexusColors.textMuted,
                        size: 28,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        )
            .animate()
            .fadeIn(delay: 180.ms, duration: 450.ms)
            .slideY(begin: 0.08, end: 0, delay: 180.ms, duration: 500.ms),

        const SizedBox(height: 36),

        // Ganhos do dia — âncora visual, sem “card grid”
        Text(
          'HOJE',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                letterSpacing: 2.5,
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 8),
        Text(
          money.format(state.profitToday),
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
                fontSize: 44,
                letterSpacing: -1,
                height: 1,
              ),
        ),
        const SizedBox(height: 6),
        Text(
          state.tripsToday == 0
              ? 'Nenhuma oferta registrada ainda'
              : '${state.tripsToday} oferta${state.tripsToday == 1 ? '' : 's'} no radar',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NexusColors.textMuted,
              ),
        ),

        const SizedBox(height: 28),

        // Meta mensal — uma barra, um propósito
        Row(
          children: [
            Text(
              'Meta do mês',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const Spacer(),
            TextButton(
              onPressed: () => context.push('/cdg'),
              style: TextButton.styleFrom(
                foregroundColor: NexusColors.accent,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Ajustar'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (state.monthlyProgress / 100).clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: NexusColors.surfaceHigh,
            color: NexusColors.accent,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${money.format(state.monthlyRemaining)} pra bater a meta',
          style: Theme.of(context).textTheme.bodySmall,
        ),

        const SizedBox(height: 32),

        // Gráfico — leve, sem moldura pesada
        Text(
          'Últimas ofertas',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 140,
          child: spots.every((s) => s == 0)
              ? Center(
                  child: Text(
                    'O gráfico aparece quando o copiloto pegar ofertas',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    minY: 0,
                    lineBarsData: [
                      LineChartBarData(
                        isCurved: true,
                        color: NexusColors.accent,
                        barWidth: 2.5,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(
                          show: true,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              NexusColors.accent.withValues(alpha: 0.28),
                              NexusColors.accent.withValues(alpha: 0.0),
                            ],
                          ),
                        ),
                        spots: [
                          for (var i = 0; i < spots.length; i++)
                            FlSpot(i.toDouble(), spots[i]),
                        ],
                      ),
                    ],
                  ),
                ),
        ),

        const SizedBox(height: 28),

        // Plano — faixa discreta
        if (!_subLoading)
          GestureDetector(
            onTap: () => context.go('/plans'),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: NexusColors.border),
                color: NexusColors.surface.withValues(alpha: 0.55),
              ),
              child: Row(
                children: [
                  Icon(
                    active ? Icons.verified_rounded : Icons.workspace_premium_outlined,
                    color: active ? NexusColors.accent : NexusColors.signal,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          active
                              ? (subMap?['planName']?.toString() ?? 'Plano ativo')
                              : 'Sem plano ativo',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        Text(
                          active
                              ? 'Gerenciar assinatura'
                              : 'Assinar, renovar ou resgatar chave',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: NexusColors.textMuted,
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 20),

        // Limiares — texto limpo, sem chips
        Text(
          'Seus limiares',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          'Bom por km  ${money.format(state.goodPerKm)}   ·   Bom por hora  ${money.format(state.goodPerHour)}',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NexusColors.textMuted,
              ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => context.push('/cdg'),
            style: TextButton.styleFrom(
              foregroundColor: NexusColors.accent,
              padding: EdgeInsets.zero,
            ),
            child: const Text('Editar limiares'),
          ),
        ),
      ],
    );
  }
}
