import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTimeRange? _range;
  String? _appFilter; // null = todos

  final _money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _moneyPlain = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _num = NumberFormat('#,##0.00', 'pt_BR');
  final _time = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NexusAppState>();
    final all = state.history;
    final apps = all.map((e) => e.appName).toSet().toList()..sort();

    var filtered = all.where((o) {
      if (_appFilter != null && o.appName != _appFilter) return false;
      if (_range != null) {
        final d = DateTime(o.createdAt.year, o.createdAt.month, o.createdAt.day);
        final start = DateTime(
          _range!.start.year,
          _range!.start.month,
          _range!.start.day,
        );
        final end = DateTime(
          _range!.end.year,
          _range!.end.month,
          _range!.end.day,
        );
        if (d.isBefore(start) || d.isAfter(end)) return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'Histórico',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: _FilterChipButton(
                  icon: Icons.calendar_today_outlined,
                  label: _rangeLabel(all),
                  onTap: () => _pickRange(context, all),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _FilterChipButton(
                  icon: Icons.apps_outlined,
                  label: _appFilter ?? 'Todos Apps',
                  onTap: () => _pickApp(context, apps),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Limpar histórico',
                onPressed: all.isEmpty
                    ? null
                    : () async {
                        final ok = await showDialog<bool>(
                          context: context,
                          builder: (ctx) => AlertDialog(
                            backgroundColor: NexusColors.surface,
                            title: const Text('Limpar histórico?'),
                            content: const Text(
                              'Isso remove todas as corridas salvas neste aparelho.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx, false),
                                child: const Text('Cancelar'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(ctx, true),
                                child: const Text('Limpar'),
                              ),
                            ],
                          ),
                        );
                        if (ok == true && context.mounted) {
                          await context.read<NexusAppState>().clearHistory();
                        }
                      },
                icon: const Icon(Icons.delete_outline, color: Color(0xFFE07A3A)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Text(
            '${filtered.length}/${all.length} registros',
            style: const TextStyle(
              color: NexusColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      all.isEmpty
                          ? 'Nenhuma corrida ainda.\nAtive o copiloto ou use “Simular oferta” no painel.'
                          : 'Nenhum registro neste filtro.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            color: NexusColors.textMuted,
                          ),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  itemCount: filtered.length,
                  itemBuilder: (context, i) {
                    final o = filtered[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _HistoryCard(
                        offer: o,
                        money: _money,
                        moneyPlain: _moneyPlain,
                        numFmt: _num,
                        dayLabel: _formatDay(o.createdAt),
                        time: _time,
                        profit: state.profitFor(o),
                        profitPct: o.value > 0
                            ? (state.profitFor(o) / o.value) * 100
                            : 0,
                        onDelete: () => state.removeOffer(o.id),
                        onShare: () => _share(o, state),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  String _formatDay(DateTime d) => '${d.day} de ${_monthShort(d.month)}';

  String _rangeLabel(List<NexusTripOffer> all) {
    if (_range != null) {
      if (_range!.start.year == _range!.end.year &&
          _range!.start.month == _range!.end.month &&
          _range!.start.day == _range!.end.day) {
        return _formatDay(_range!.start);
      }
      return '${_range!.start.day} a ${_range!.end.day} de ${_monthShort(_range!.end.month)}';
    }
    if (all.isEmpty) return 'Período';
    final newest = all.first.createdAt;
    final oldest = all.last.createdAt;
    if (newest.day == oldest.day &&
        newest.month == oldest.month &&
        newest.year == oldest.year) {
      return _formatDay(newest);
    }
    return '${oldest.day} a ${newest.day} de ${_monthShort(newest.month)}';
  }

  String _monthShort(int m) {
    const names = [
      'jan',
      'fev',
      'mar',
      'abr',
      'mai',
      'jun',
      'jul',
      'ago',
      'set',
      'out',
      'nov',
      'dez',
    ];
    return names[(m - 1).clamp(0, 11)];
  }

  Future<void> _pickRange(
    BuildContext context,
    List<NexusTripOffer> all,
  ) async {
    final now = DateTime.now();
    final first = all.isEmpty
        ? now.subtract(const Duration(days: 30))
        : all.last.createdAt;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(first.year, first.month, first.day)
          .subtract(const Duration(days: 1)),
      lastDate: DateTime(now.year, now.month, now.day)
          .add(const Duration(days: 1)),
      initialDateRange: _range ??
          (all.isEmpty
              ? null
              : DateTimeRange(
                  start: DateTime(
                    all.last.createdAt.year,
                    all.last.createdAt.month,
                    all.last.createdAt.day,
                  ),
                  end: DateTime(
                    all.first.createdAt.year,
                    all.first.createdAt.month,
                    all.first.createdAt.day,
                  ),
                )),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: NexusColors.neonCyan,
              surface: NexusColors.surface,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) setState(() => _range = picked);
  }

  Future<void> _pickApp(BuildContext context, List<String> apps) async {
    final choice = await showModalBottomSheet<String?>(
      context: context,
      backgroundColor: NexusColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              ListTile(
                title: const Text('Todos Apps'),
                trailing: _appFilter == null
                    ? const Icon(Icons.check, color: NexusColors.neonCyan)
                    : null,
                onTap: () => Navigator.pop(ctx, ''),
              ),
              for (final a in apps)
                ListTile(
                  title: Text(a),
                  trailing: _appFilter == a
                      ? const Icon(Icons.check, color: NexusColors.neonCyan)
                      : null,
                  onTap: () => Navigator.pop(ctx, a),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (choice == null) return;
    setState(() => _appFilter = choice.isEmpty ? null : choice);
  }

  Future<void> _share(NexusTripOffer o, NexusAppState state) async {
    final profit = state.profitFor(o);
    final pct = o.value > 0 ? (profit / o.value) * 100 : 0.0;
    final text = StringBuffer()
      ..writeln('${o.appName} · ${_money.format(o.value)}')
      ..writeln(
        '${_num.format(o.perKm)}/km · ${_num.format(o.perHour)}/h'
        '${o.rating > 0 ? ' · nota ${o.ratingLabel}' : ''}',
      )
      ..writeln(
        'Lucro ${_money.format(profit)} (${pct.round()}%)',
      );
    if (o.pickup != null) text.writeln('De: ${o.pickup}');
    if (o.destination != null) text.writeln('Para: ${o.destination}');
    await Clipboard.setData(ClipboardData(text: text.toString()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Resumo da corrida copiado')),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: NexusColors.surfaceHigh,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 16, color: const Color(0xFFE07A3A)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.offer,
    required this.money,
    required this.moneyPlain,
    required this.numFmt,
    required this.dayLabel,
    required this.time,
    required this.profit,
    required this.profitPct,
    required this.onDelete,
    required this.onShare,
  });

  final NexusTripOffer offer;
  final NumberFormat money;
  final NumberFormat moneyPlain;
  final NumberFormat numFmt;
  final String dayLabel;
  final DateFormat time;
  final double profit;
  final double profitPct;
  final VoidCallback onDelete;
  final VoidCallback onShare;

  static const _orange = Color(0xFFE07A3A);
  static const _profitBg = Color(0xFF3A1C1C);

  @override
  Widget build(BuildContext context) {
    final o = offer;
    return NexusGlassCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 8, 0),
            child: Row(
              children: [
                _AppBadge(name: o.appName),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$dayLabel · ${time.format(o.createdAt)}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.work_outline,
                            size: 12,
                            color: NexusColors.textMuted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            o.appName,
                            style: const TextStyle(
                              color: NexusColors.textMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _IconAction(
                  icon: Icons.delete_outline,
                  onTap: onDelete,
                ),
                _IconAction(
                  icon: Icons.ios_share_outlined,
                  onTap: onShare,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    money.format(o.value),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                  ),
                ),
                _MetricCol(label: 'R\$/km', value: numFmt.format(o.perKm)),
                const SizedBox(width: 14),
                _MetricCol(label: 'R\$/hr', value: numFmt.format(o.perHour)),
                const SizedBox(width: 14),
                _MetricCol(
                  label: 'Nota',
                  value: o.ratingLabel,
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: _profitBg,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'Lucro: ${moneyPlain.format(profit)} (${profitPct.round()}%)',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          Container(
            margin: const EdgeInsets.fromLTRB(14, 8, 14, 0),
            height: 2,
            color: const Color(0xFF8B2E2E),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(
              children: [
                const Icon(Icons.route, size: 16, color: NexusColors.textMuted),
                const SizedBox(width: 6),
                Text(
                  '${o.distanceKm.toStringAsFixed(2)} km',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(width: 14),
                const Icon(
                  Icons.schedule,
                  size: 16,
                  color: NexusColors.textMuted,
                ),
                const SizedBox(width: 6),
                Text('${o.minutes} min', style: const TextStyle(fontSize: 13)),
                if (o.isLongTrip) ...[
                  const SizedBox(width: 14),
                  const Icon(Icons.info_outline, size: 16, color: _orange),
                  const SizedBox(width: 4),
                  const Text(
                    'Viagem longa',
                    style: TextStyle(
                      color: _orange,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if ((o.pickup?.isNotEmpty ?? false) ||
              (o.destination?.isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 14,
                    child: Column(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                        ),
                        Container(
                          width: 2,
                          height: 28,
                          color: NexusColors.border,
                        ),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          o.pickup?.isNotEmpty == true
                              ? o.pickup!
                              : 'Embarque',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, height: 1.25),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          o.destination?.isNotEmpty == true
                              ? o.destination!
                              : 'Destino',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            height: 1.25,
                            color: NexusColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: NexusColors.textMuted,
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }
}

class _MetricCol extends StatelessWidget {
  const _MetricCol({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: NexusColors.textMuted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 14,
          ),
        ),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Material(
        color: const Color(0xFFE07A3A).withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(icon, size: 18, color: const Color(0xFFE07A3A)),
          ),
        ),
      ),
    );
  }
}

class _AppBadge extends StatelessWidget {
  const _AppBadge({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.isNotEmpty ? name[0].toUpperCase() : '?';
    final color = switch (name.toLowerCase()) {
      'uber' => const Color(0xFF000000),
      '99' => const Color(0xFFFFDD00),
      'indrive' => const Color(0xFFC2F734),
      'ifood' => const Color(0xFFEA1D2C),
      _ => NexusColors.neonCyan,
    };
    final fg = name.toLowerCase() == '99' || name.toLowerCase() == 'indrive'
        ? Colors.black
        : Colors.white;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: NexusColors.border),
      ),
      child: Text(
        letter,
        style: TextStyle(
          color: fg,
          fontWeight: FontWeight.w900,
          fontSize: 16,
        ),
      ),
    );
  }
}
