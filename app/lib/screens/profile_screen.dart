import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_app_info.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_support.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<NexusAuthService>();
    final user = auth.user;
    final raw = (user?.id ?? 'NEXUS0').replaceAll('-', '').toUpperCase();
    final invite = (raw.length >= 5 ? raw.substring(0, 5) : raw.padRight(5, 'X'));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(
          'Perfil',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
        ),
        const SizedBox(height: 20),
        NexusGlassCard(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: NexusColors.neonCyan.withValues(alpha: 0.2),
              child: const Icon(Icons.person_outline, color: NexusColors.neonCyan),
            ),
            title: Text(user?.name ?? '—'),
            subtitle: Text(user?.email ?? ''),
          ),
        ),
        const SizedBox(height: 12),
        NexusGlassCard(
          accent: NexusColors.neonAmber,
          onTap: () {
            Clipboard.setData(ClipboardData(text: invite));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Código $invite copiado')),
            );
          },
          child: ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Convide seus amigos'),
            subtitle: const Text('Toque para copiar seu código'),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: NexusColors.surfaceHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(invite, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ),
        const SizedBox(height: 12),
        NexusGlassCard(
          child: ListTile(
            title: const Text('Configurações'),
            trailing: const Icon(Icons.settings),
            onTap: () => context.push('/settings'),
          ),
        ),
        const SizedBox(height: 10),
        NexusGlassCard(
          child: ListTile(
            title: const Text('Minha assinatura'),
            trailing: const Icon(Icons.badge_outlined),
            onTap: () => context.go('/plans'),
          ),
        ),
        const SizedBox(height: 10),
        NexusGlassCard(
          child: ListTile(
            title: const Text('Cálculo de Ganhos'),
            trailing: const Icon(Icons.tune),
            onTap: () => context.push('/cdg'),
          ),
        ),
        const SizedBox(height: 10),
        NexusGlassCard(
          child: ListTile(
            title: const Text('Aparência do cartão'),
            subtitle: const Text('O que aparece primeiro, tempo, nota'),
            trailing: const Icon(Icons.dashboard_customize_outlined),
            onTap: () => context.push('/appearance'),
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
            subtitle: const Text('Envia direto pro suporte / painel'),
            trailing: const Icon(Icons.bug_report_outlined),
            onTap: () => context.push('/report'),
          ),
        ),
        const SizedBox(height: 10),
        NexusGlassCard(
          child: ListTile(
            leading: const Icon(Icons.system_update_alt, color: NexusColors.neonCyan),
            title: const Text('Versão instalada'),
            subtitle: Text(NexusAppInfo.versionLabel),
            trailing: Text(
              'build ${NexusAppInfo.buildNumber}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 10),
        NexusGlassCard(
          child: ListTile(
            leading: const Icon(Icons.code, color: NexusColors.neonCyan),
            title: const Text('Desenvolvido por'),
            subtitle: Text(NexusSupport.developerName),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: () async {
            await auth.logout();
            if (context.mounted) context.go('/auth');
          },
          child: const Text('Sair'),
        ),
      ],
    );
  }
}
