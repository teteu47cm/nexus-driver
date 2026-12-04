import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/copilot_toggle.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class CopilotScreen extends StatefulWidget {
  const CopilotScreen({super.key});

  @override
  State<CopilotScreen> createState() => _CopilotScreenState();
}

class _CopilotScreenState extends State<CopilotScreen> {
  bool _overlayGranted = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _refreshNative();
  }

  Future<void> _refreshNative() async {
    final overlay = await NexusNativeBridge.canDrawOverlays();
    if (!mounted) return;
    await context.read<NexusAppState>().syncCopilotFromNative();
    if (!mounted) return;
    setState(() {
      _overlayGranted = overlay;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<NexusAppState>();

    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: NexusColors.neonCyan),
      );
    }

    return RefreshIndicator(
      color: NexusColors.neonCyan,
      onRefresh: _refreshNative,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Copiloto',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
              ),
              IconButton(
                tooltip: 'Tutorial',
                onPressed: () => context.push('/tutorial'),
                icon: const Icon(Icons.school_outlined),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Motor, overlay, apps e atalhos de configuração.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: NexusColors.textMuted,
                ),
          ),
          const SizedBox(height: 20),
          NexusGlassCard(
            accent: NexusColors.neonGreen,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Motor Nexus'),
              subtitle: const Text('Serviço em primeiro plano'),
              value: state.copilotEnabled,
              onChanged: (v) async {
                await toggleCopilotMotor(context, enable: v);
                await _refreshNative();
              },
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Um interruptor só. Ao ligar, o cartão nas ofertas também fica ativo.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: NexusColors.textMuted,
                ),
          ),
          const SizedBox(height: 12),
          NexusGlassCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sobrepor apps'),
              subtitle: Text(
                _overlayGranted
                    ? 'Permissão OK — necessária pro card'
                    : 'Falta permissão — toque pra ativar',
              ),
              trailing: Icon(
                _overlayGranted ? Icons.check_circle : Icons.warning_amber_rounded,
                color: _overlayGranted
                    ? NexusColors.neonGreen
                    : NexusColors.neonAmber,
              ),
              onTap: () async {
                if (_overlayGranted) return;
                final go = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: NexusColors.surface,
                    title: const Text('Falta permissão de sobrepor'),
                    content: const Text(
                      'Pra mostrar o card em cima do Uber/99. Deseja ativar agora?',
                    ),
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
                if (go == true) {
                  await NexusNativeBridge.requestOverlayPermission();
                  await _refreshNative();
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          NexusGlassCard(
            accent: NexusColors.neonPurple,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Acessibilidade Nexus'),
              subtitle: Text(
                state.accessibilityGranted
                    ? 'Serviço Nexus ativo'
                    : 'Falta ativar — toque pra liberar',
              ),
              trailing: Icon(
                state.accessibilityGranted
                    ? Icons.check_circle
                    : Icons.warning_amber_rounded,
                color: state.accessibilityGranted
                    ? NexusColors.neonGreen
                    : NexusColors.neonAmber,
              ),
              onTap: () async {
                if (state.accessibilityGranted) return;
                final go = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    backgroundColor: NexusColors.surface,
                    title: const Text('Falta acessibilidade'),
                    content: const Text(
                      'Sem isso o Nexus não lê a oferta. Deseja ativar agora?',
                    ),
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
                if (go == true) {
                  await NexusNativeBridge.openAccessibilitySettings();
                  await _refreshNative();
                }
              },
            ),
          ),
          const SizedBox(height: 16),
          Text('Módulos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calculate_outlined),
              title: const Text('Cálculo de Ganhos'),
              subtitle: const Text('Apps, filtros Ruim/Bom, voz'),
              trailing: IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => context.push('/cdg'),
              ),
              onTap: () => context.push('/cdg'),
            ),
          ),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.dashboard_customize_outlined),
              title: const Text('Aparência do cartão'),
              subtitle: const Text('Ordem (valor, km, nota…), tempo na tela'),
              trailing: IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => context.push('/appearance'),
              ),
              onTap: () => context.push('/appearance'),
            ),
          ),
          const SizedBox(height: 8),
          NexusGlassCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Câmera Secreta'),
              subtitle: const Text('Preferências de gravação'),
              trailing: IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => context.push('/camera'),
              ),
              onTap: () => context.push('/camera'),
            ),
          ),
          const SizedBox(height: 16),
          Text('Apps rápidos', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...['com.ubercab.driver', 'com.app99.driver', 'sinet.startup.inDriver']
              .map((pkg) {
            final name = NexusAppState.appLabels[pkg] ?? pkg;
            final on = state.monitoredApps[pkg] ?? false;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: NexusGlassCard(
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(name),
                  subtitle: Text(pkg, style: const TextStyle(fontSize: 11)),
                  value: on,
                  onChanged: (v) => state.setAppEnabled(pkg, v),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
