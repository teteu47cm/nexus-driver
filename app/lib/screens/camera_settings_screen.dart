import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:nexus_driver/services/nexus_native_bridge.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class CameraSettingsScreen extends StatefulWidget {
  const CameraSettingsScreen({super.key});

  @override
  State<CameraSettingsScreen> createState() => _CameraSettingsScreenState();
}

class _CameraSettingsScreenState extends State<CameraSettingsScreen> {
  String lens = 'Frontal';
  String quality = 'Média';
  bool recording = false;
  bool camOk = false;
  List<String> videos = [];

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final rec = await NexusNativeBridge.isCameraRecording();
    final ok = await NexusNativeBridge.hasCameraPermission();
    final list = await NexusNativeBridge.listCameraVideos();
    if (!mounted) return;
    setState(() {
      recording = rec;
      camOk = ok;
      videos = list;
    });
  }

  Future<void> _toggleRecord() async {
    final allowed = context.read<NexusAppState>().toolsAllowed;
    if (!recording && !allowed) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: NexusColors.surface,
          title: const Text('Ferramentas bloqueadas'),
          content: Text(
            context.read<NexusAppState>().toolsBlockReason ??
                'Sem plano ativo. Assine para gravar.',
          ),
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
      if (go == true && mounted) context.go('/plans');
      return;
    }
    if (!camOk) {
      await NexusNativeBridge.requestCameraPermission();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      await _refresh();
      if (!camOk) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permita o acesso à câmera')),
        );
        return;
      }
    }
    if (recording) {
      await NexusNativeBridge.stopCameraRecord();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vídeo salvo em Filmes/NexusDriver')),
      );
    } else {
      final started =
          await NexusNativeBridge.startCameraRecord(front: lens == 'Frontal');
      if (!mounted) return;
      if (!started) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Autorize a câmera quando o Android pedir e toque em Gravar de novo',
            ),
          ),
        );
        await _refresh();
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Gravação iniciada sem preview na tela. Use o botão N flutuante para parar.',
          ),
        ),
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NexusColors.surface,
      appBar: AppBar(
        title: const Text('Câmera Secreta'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            NexusGlassCard(
              accent: recording ? NexusColors.neonAmber : NexusColors.neonCyan,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recording
                        ? 'Gravação ativa (sem preview na tela)'
                        : 'Gravação discreta',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pelo botão flutuante “N” (com o motor ligado) você grava e para. O vídeo salva em Filmes/NexusDriver na galeria.',
                    style: TextStyle(color: NexusColors.textMuted, height: 1.35),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _toggleRecord,
                    icon: Icon(recording ? Icons.stop : Icons.videocam),
                    label: Text(recording ? 'Parar e salvar' : 'Gravar agora'),
                  ),
                  if (!camOk) ...[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () async {
                        await NexusNativeBridge.requestCameraPermission();
                        await _refresh();
                      },
                      child: const Text('Permitir câmera'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            NexusGlassCard(
              child: ListTile(
                title: const Text('Botão de atalho'),
                subtitle: const Text('Mostra o “N” flutuante sobre os apps'),
                trailing: const Icon(Icons.open_in_new),
                onTap: () async {
                  final ok = await NexusNativeBridge.canDrawOverlays();
                  if (!ok) {
                    await NexusNativeBridge.requestOverlayPermission();
                    return;
                  }
                  await NexusNativeBridge.showShortcutBubble();
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Botão N ativo. Toque nele para o menu.'),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            _Choice(
              title: 'Lente',
              value: lens,
              options: const ['Frontal', 'Traseira'],
              onChanged: (v) => setState(() => lens = v),
            ),
            _Choice(
              title: 'Qualidade',
              value: quality,
              options: const ['Baixa', 'Média', 'Alta'],
              onChanged: (v) => setState(() => quality = v),
            ),
            const SizedBox(height: 8),
            Text(
              'Gravações neste aparelho',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            if (videos.isEmpty)
              const NexusGlassCard(
                child: Text(
                  'Nenhum vídeo ainda.',
                  style: TextStyle(color: NexusColors.textMuted),
                ),
              )
            else
              ...videos.take(20).map(
                    (p) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: NexusGlassCard(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.movie_outlined),
                          title: Text(
                            p.split(RegExp(r'[\\/]')).last,
                            style: const TextStyle(fontSize: 13),
                          ),
                          subtitle: const Text(
                            'Também em Filmes/NexusDriver',
                            style: TextStyle(fontSize: 11),
                          ),
                        ),
                      ),
                    ),
                  ),
            TextButton(onPressed: _refresh, child: const Text('Atualizar lista')),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final String title;
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: NexusGlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: options
                  .map(
                    (o) => ChoiceChip(
                      label: Text(o),
                      selected: value == o,
                      onSelected: (_) => onChanged(o),
                    ),
                  )
                  .toList(),
            ),
          ],
        ),
      ),
    );
  }
}
