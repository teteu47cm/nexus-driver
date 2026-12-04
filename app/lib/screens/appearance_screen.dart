import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  /// Chips curtos estilo GigU — lado a lado, marca o que quer.
  static const metricCatalog = <String, ({String short, String full})>{
    'value': (short: 'Valor', full: 'Valor da corrida'),
    'perKm': (short: '\$/Km', full: 'Ganho por km'),
    'distance': (short: 'Km', full: 'Distância'),
    'rating': (short: 'Nota', full: 'Nota do passageiro'),
    'perHour': (short: '\$/Hora', full: 'Ganho por hora'),
    'time': (short: 'Tempo', full: 'Duração da viagem'),
    'profit': (short: 'Lucro', full: 'Lucro estimado'),
    'perMin': (short: '\$/Min', full: 'Ganho por minuto'),
    'profitPct': (short: 'Lucro %', full: 'Percentual de lucro'),
    'profitHour': (short: 'Lucro/h', full: 'Lucro por hora'),
  };

  static const _sample = {
    'value': 'R\$ 21,00',
    'perKm': 'R\$ 1,71/km',
    'distance': '12,3 km',
    'rating': 'Nota 4,87 (597)',
    'perHour': 'R\$ 50/h',
    'time': '25 min',
    'profit': 'Lucro R\$ 15,12',
    'perMin': 'R\$ 0,60/min',
    'profitPct': 'Lucro 72%',
    'profitHour': 'Lucro R\$ 36/h',
  };

  static const _maxMetrics = 8;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NexusAppState>();
    final order = state.metricOrder;

    return Scaffold(
      backgroundColor: NexusColors.surface,
      appBar: AppBar(
        title: const Text('Aparência do cartão'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            NexusGlassCard(
              accent: NexusColors.neonGreen,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Text(
                        'Preview do cartão',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Text(
                        '${order.length}/$_maxMetrics',
                        style: const TextStyle(
                          color: NexusColors.textMuted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'NEXUS · Uber · BOM',
                    style: TextStyle(
                      color: NexusColors.neonGreen,
                      fontSize: state.overlayFontSize,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (order.isEmpty)
                    Text(
                      'Marque as métricas abaixo',
                      style: TextStyle(
                        color: NexusColors.textMuted,
                        fontSize: (state.overlayFontSize - 2).clamp(10, 18),
                      ),
                    )
                  else
                    Text(
                      order.map((k) => _sample[k] ?? k).join(' · '),
                      style: TextStyle(
                        color: NexusColors.textPrimary,
                        fontSize: (state.overlayFontSize - 2).clamp(10, 18),
                        height: 1.35,
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Some após ${state.overlayDurationSec}s',
                    style: const TextStyle(
                      color: NexusColors.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Ordem das métricas',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Toque para marcar. O número é a ordem no cartão. Arraste a faixa abaixo para reordenar.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: NexusColors.textMuted,
                    height: 1.35,
                  ),
            ),
            const SizedBox(height: 12),
            if (order.isNotEmpty) ...[
              NexusGlassCard(
                padding: const EdgeInsets.fromLTRB(10, 12, 10, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Ordem atual · arraste para mudar',
                      style: TextStyle(
                        color: NexusColors.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 40,
                      child: ReorderableListView.builder(
                        scrollDirection: Axis.horizontal,
                        buildDefaultDragHandles: false,
                        itemCount: order.length,
                        onReorder: (oldIndex, newIndex) {
                          if (newIndex > oldIndex) newIndex--;
                          final next = List<String>.from(order);
                          final item = next.removeAt(oldIndex);
                          next.insert(newIndex, item);
                          state.updateAppearance({'metrics': next});
                        },
                        itemBuilder: (context, i) {
                          final key = order[i];
                          final label =
                              metricCatalog[key]?.short ?? key;
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey('ord-$key'),
                            index: i,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _OrderPill(
                                index: i + 1,
                                label: label,
                                onRemove: () {
                                  final next = List<String>.from(order)
                                    ..removeAt(i);
                                  state.updateAppearance({'metrics': next});
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            NexusGlassCard(
              padding: const EdgeInsets.all(12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 8.0;
                  final tileW = (constraints.maxWidth - gap) / 2;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: metricCatalog.entries.map((e) {
                      final selectedIndex = order.indexOf(e.key);
                      final selected = selectedIndex >= 0;
                      return SizedBox(
                        width: tileW,
                        child: _MetricTile(
                          short: e.value.short,
                          full: e.value.full,
                          selected: selected,
                          orderNumber: selected ? selectedIndex + 1 : null,
                          onTap: () {
                            final next = List<String>.from(order);
                            if (selected) {
                              next.remove(e.key);
                            } else {
                              if (next.length >= _maxMetrics) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Máximo de $_maxMetrics métricas no cartão',
                                    ),
                                  ),
                                );
                                return;
                              }
                              next.add(e.key);
                            }
                            state.updateAppearance({'metrics': next});
                          },
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text(
              order.isEmpty
                  ? 'Nenhuma selecionada'
                  : '${order.length} selecionada${order.length == 1 ? '' : 's'} · máx. $_maxMetrics',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: NexusColors.textMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Tempo do cartão na tela',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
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
                      fontSize: 18,
                      color: NexusColors.neonCyan,
                    ),
                  ),
                  Slider(
                    value: state.overlayDurationSec.toDouble().clamp(2, 20),
                    min: 2,
                    max: 20,
                    divisions: 18,
                    label: '${state.overlayDurationSec}s',
                    onChanged: (v) =>
                        state.updateAppearance({'durationSec': v.round()}),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Tema',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            NexusGlassCard(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  for (final t in const [
                    ('semaforo', 'Semáforo'),
                    ('escuro', 'Escuro'),
                    ('claro', 'Claro'),
                  ])
                    Expanded(
                      child: _SegButton(
                        label: t.$2,
                        selected: state.overlayTheme == t.$1,
                        onTap: () =>
                            state.updateAppearance({'theme': t.$1}),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Posição',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            NexusGlassCard(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  for (final p in const [
                    ('top', 'Topo'),
                    ('left', 'Esq.'),
                    ('center', 'Centro'),
                    ('right', 'Dir.'),
                  ])
                    Expanded(
                      child: _SegButton(
                        label: p.$2,
                        selected: state.overlayPosition == p.$1,
                        onTap: () =>
                            state.updateAppearance({'position': p.$1}),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Tamanho',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            NexusGlassCard(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  for (final s in const [
                    ('pequeno', 'Pequeno'),
                    ('medio', 'Médio'),
                    ('grande', 'Grande'),
                  ])
                    Expanded(
                      child: _SegButton(
                        label: s.$2,
                        selected: state.floatingSize == s.$1,
                        onTap: () =>
                            state.updateAppearance({'floatingSize': s.$1}),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            NexusGlassCard(
              child: Column(
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      'Opacidade ${(state.overlayOpacity * 100).round()}%',
                    ),
                    subtitle: Slider(
                      value: state.overlayOpacity,
                      min: 0.3,
                      max: 1,
                      onChanged: (v) =>
                          state.updateAppearance({'opacity': v}),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Fonte ${state.overlayFontSize.round()}'),
                    subtitle: Slider(
                      value: state.overlayFontSize,
                      min: 11,
                      max: 20,
                      onChanged: (v) =>
                          state.updateAppearance({'fontSize': v}),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Modo daltônico'),
                    value: state.colorBlindMode,
                    onChanged: (v) =>
                        state.updateAppearance({'colorBlind': v}),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            NexusGlassCard(
              accent: NexusColors.neonAmber,
              onTap: () => context.push('/cdg'),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.star_half_rounded,
                  color: NexusColors.neonAmber,
                ),
                title: const Text('Filtros de nota do passageiro'),
                subtitle: Text(
                  'Ruim < ${state.badRating.toStringAsFixed(2)} · Bom ≥ ${state.goodRating.toStringAsFixed(2)}',
                  style: const TextStyle(color: NexusColors.textMuted),
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.short,
    required this.full,
    required this.selected,
    required this.orderNumber,
    required this.onTap,
  });

  final String short;
  final String full;
  final bool selected;
  final int? orderNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? NexusColors.neonCyan.withValues(alpha: 0.14)
          : NexusColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? NexusColors.neonCyan.withValues(alpha: 0.7)
                  : NexusColors.border,
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      short,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: selected
                            ? NexusColors.neonCyan
                            : NexusColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      full,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: NexusColors.textMuted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (selected && orderNumber != null)
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: NexusColors.neonCyan,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    '$orderNumber',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                )
              else
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: NexusColors.border, width: 1.5),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderPill extends StatelessWidget {
  const _OrderPill({
    required this.index,
    required this.label,
    required this.onRemove,
  });

  final int index;
  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NexusColors.neonCyan.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onRemove,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.only(left: 4, right: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: NexusColors.neonCyan.withValues(alpha: 0.45),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: NexusColors.neonCyan,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$index',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 11,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.drag_indicator, size: 16, color: NexusColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegButton extends StatelessWidget {
  const _SegButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: selected
            ? NexusColors.neonCyan.withValues(alpha: 0.2)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? NexusColors.neonCyan.withValues(alpha: 0.6)
                    : Colors.transparent,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                fontSize: 12,
                color: selected ? NexusColors.neonCyan : NexusColors.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
