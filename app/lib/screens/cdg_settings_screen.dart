import 'package:flutter/material.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class CdgSettingsScreen extends StatefulWidget {
  const CdgSettingsScreen({super.key});

  @override
  State<CdgSettingsScreen> createState() => _CdgSettingsScreenState();
}

class _CdgSettingsScreenState extends State<CdgSettingsScreen> {
  late final TextEditingController _msg;

  @override
  void initState() {
    super.initState();
    _msg = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _msg.text = context.read<NexusAppState>().passengerMessage;
    });
  }

  @override
  void dispose() {
    _msg.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NexusAppState>();

    return Scaffold(
      backgroundColor: NexusColors.surface,
      appBar: AppBar(
        title: const Text('Cálculo de Ganhos'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text('Apps monitorados', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...NexusAppState.appLabels.entries.map((e) {
            final on = state.monitoredApps[e.key] ?? false;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: NexusGlassCard(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.value),
                  subtitle: Text(e.key, style: const TextStyle(fontSize: 11)),
                  value: on,
                  onChanged: (v) => state.setAppEnabled(e.key, v),
                ),
              ),
            );
          }),
          const SizedBox(height: 16),
          Text('Filtros do semáforo', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Define o que é ruim / bom. A nota do passageiro entra no verdito junto com km e hora.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: NexusColors.textMuted,
                ),
          ),
          const SizedBox(height: 8),
          NexusGlassCard(
            accent: NexusColors.neonAmber,
            child: Column(
              children: [
                _DualSlider(
                  label: 'Nota do passageiro',
                  unit: '',
                  bad: state.badRating,
                  good: state.goodRating,
                  min: 3.5,
                  max: 5.0,
                  onChanged: (b, g) => state.updateTargets(badRate: b, goodRate: g),
                ),
                const Divider(height: 24),
                _DualSlider(
                  label: 'Ganho por km',
                  unit: 'R\$/km',
                  bad: state.badPerKm,
                  good: state.goodPerKm,
                  min: 1,
                  max: 8,
                  onChanged: (b, g) => state.updateTargets(badKm: b, goodKm: g),
                ),
                const Divider(height: 24),
                _DualSlider(
                  label: 'Ganho por hora',
                  unit: 'R\$/h',
                  bad: state.badPerHour,
                  good: state.goodPerHour,
                  min: 20,
                  max: 150,
                  onChanged: (b, g) => state.updateTargets(badHour: b, goodHour: g),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Gasolina / combustível', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Usado no cartão quando “Lucro” estiver marcado: valor − custo da gasolina no trajeto.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: NexusColors.textMuted,
                ),
          ),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(child: Text('Preço do litro')),
                    Text(
                      'R\$ ${state.fuelPerLiter.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: NexusColors.neonCyan,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: state.fuelPerLiter.clamp(3.5, 12),
                  min: 3.5,
                  max: 12,
                  divisions: 85,
                  onChanged: (v) => state.updateFuel(literPrice: v),
                ),
                Row(
                  children: [
                    const Expanded(child: Text('Consumo médio')),
                    Text(
                      '${state.kmPerLiter.toStringAsFixed(1)} km/L',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: NexusColors.neonCyan,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: state.kmPerLiter.clamp(5, 20),
                  min: 5,
                  max: 20,
                  divisions: 30,
                  onChanged: (v) => state.updateFuel(consumption: v),
                ),
                Text(
                  'Ex.: 12 km com esses valores ≈ custo R\$ ${(12 / state.kmPerLiter * state.fuelPerLiter).toStringAsFixed(2)}',
                  style: const TextStyle(
                    color: NexusColors.textMuted,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Tempo do cartão', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Quanto tempo a mensagem dos cálculos fica na tela.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: NexusColors.textMuted,
                ),
          ),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${state.overlayDurationSec} segundos',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: NexusColors.neonCyan,
                  ),
                ),
                Slider(
                  value: state.overlayDurationSec.toDouble().clamp(2, 20),
                  min: 2,
                  max: 20,
                  divisions: 18,
                  onChanged: (v) =>
                      state.updateAppearance({'durationSec': v.round()}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Meta mensal', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          NexusGlassCard(
            accent: NexusColors.neonGreen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'R\$ ${state.monthlyGoal.toStringAsFixed(0)} − R\$ ${state.monthlyCosts.toStringAsFixed(0)} = R\$ ${state.monthlyRemaining.toStringAsFixed(0)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${state.monthlyProgress.toStringAsFixed(1)}% da meta líquida',
                  style: const TextStyle(color: NexusColors.textMuted),
                ),
                const SizedBox(height: 12),
                _MoneySlider(
                  label: 'Meta de lucro',
                  value: state.monthlyGoal,
                  min: 1000,
                  max: 20000,
                  onChanged: (v) => state.updateMonthly(goal: v),
                ),
                _MoneySlider(
                  label: 'Custos mensais',
                  value: state.monthlyCosts,
                  min: 0,
                  max: 10000,
                  onChanged: (v) => state.updateMonthly(costs: v),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Áudio e avançado', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Resumo por voz'),
                  subtitle: const Text('TTS fala o verdito da oferta'),
                  value: state.voiceEnabled,
                  onChanged: (v) => state.updateFeatures(voice: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Captura automática'),
                  subtitle: const Text('Salva print da oferta'),
                  value: state.autoScreenshot,
                  onChanged: (v) => state.updateFeatures(screenshot: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Links Maps na notificação'),
                  subtitle: const Text(
                    'A barra mostra só a última corrida; toque abre o histórico',
                  ),
                  value: state.mapsNotification,
                  onChanged: (v) => state.updateFeatures(mapsNotif: v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mensagem ao passageiro'),
                  subtitle: const Text('Copia para a área de transferência'),
                  value: state.passengerMessageEnabled,
                  onChanged: (v) => state.updateFeatures(passengerMsg: v),
                ),
                TextField(
                  controller: _msg,
                  decoration: const InputDecoration(labelText: 'Mensagem padrão'),
                  onSubmitted: (v) => state.updateFeatures(message: v),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => state.updateFeatures(message: _msg.text),
                    child: const Text('Salvar mensagem'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _DualSlider extends StatelessWidget {
  const _DualSlider({
    required this.label,
    required this.unit,
    required this.bad,
    required this.good,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String unit;
  final double bad;
  final double good;
  final double min;
  final double max;
  final void Function(double bad, double good) onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              'Ruim ${bad.toStringAsFixed(2)} $unit',
              style: const TextStyle(color: NexusColors.neonRed, fontSize: 12),
            ),
            const Spacer(),
            Text(
              'Bom ${good.toStringAsFixed(2)} $unit',
              style: const TextStyle(color: NexusColors.neonGreen, fontSize: 12),
            ),
          ],
        ),
        RangeSlider(
          values: RangeValues(
            bad.clamp(min, max),
            good.clamp(min, max),
          ),
          min: min,
          max: max,
          onChanged: (v) => onChanged(v.start, v.end),
        ),
      ],
    );
  }
}

class _MoneySlider extends StatelessWidget {
  const _MoneySlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(label)),
            Text(
              'R\$ ${value.toStringAsFixed(0)}',
              style: const TextStyle(
                color: NexusColors.neonCyan,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      ],
    );
  }
}
