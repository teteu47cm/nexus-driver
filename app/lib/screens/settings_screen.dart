import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_app_info.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_support.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<NexusAuthService>();

    return Scaffold(
      backgroundColor: NexusColors.surface,
      appBar: AppBar(
        title: const Text('Configurações'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          NexusGlassCard(
            child: ListTile(
              title: const Text('Editar perfil'),
              subtitle: Text(auth.user?.email ?? '—'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/profile'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: ListTile(
              title: const Text('Cálculo de Ganhos'),
              subtitle: const Text('Apps, filtros, voz, avançado'),
              trailing: const Icon(Icons.tune),
              onTap: () => context.push('/cdg'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: ListTile(
              title: const Text('Aparência do cartão'),
              subtitle: const Text('Ordem das métricas, nota, duração'),
              trailing: const Icon(Icons.dashboard_customize_outlined),
              onTap: () => context.push('/appearance'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: ListTile(
              title: const Text('Câmera secreta'),
              subtitle: const Text('Gravação (em breve / ajustes)'),
              trailing: const Icon(Icons.videocam_outlined),
              onTap: () => context.push('/camera'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: ListTile(
              title: const Text('Tutorial guiado'),
              trailing: const Icon(Icons.school_outlined),
              onTap: () => context.push('/tutorial'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            accent: NexusColors.neonGreen,
            child: ListTile(
              title: const Text('Suporte no WhatsApp'),
              subtitle: Text(NexusSupport.phoneDisplay),
              trailing: const Icon(Icons.chat_outlined),
              onTap: () => NexusSupport.openWhatsApp(),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            accent: NexusColors.neonAmber,
            child: ListTile(
              title: const Text('Reportar erro'),
              subtitle: const Text('Manda pro painel admin pra gente corrigir'),
              trailing: const Icon(Icons.bug_report_outlined),
              onTap: () => context.push('/report'),
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: ListTile(
              title: const Text('Sobre'),
              subtitle: Text(
                '${NexusAppInfo.fullLabel}\n'
                'Desenvolvido por ${NexusSupport.developerName}',
              ),
            ),
          ),
          const SizedBox(height: 24),
          OutlinedButton(
            onPressed: () async {
              await auth.logout();
              if (context.mounted) context.go('/auth');
            },
            child: const Text('Sair da conta'),
          ),
        ],
      ),
      ),
    );
  }
}
