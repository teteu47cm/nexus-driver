import 'package:flutter/material.dart';
import 'package:nexus_driver/services/nexus_app_info.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_support.dart';
import 'package:nexus_driver/services/nexus_telemetry_service.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class ReportErrorScreen extends StatefulWidget {
  const ReportErrorScreen({super.key});

  @override
  State<ReportErrorScreen> createState() => _ReportErrorScreenState();
}

class _ReportErrorScreenState extends State<ReportErrorScreen> {
  final _formKey = GlobalKey<FormState>();
  final _message = TextEditingController();
  String _category = 'Bug / erro';
  bool _sending = false;

  static const _categories = [
    'Bug / erro',
    'Cálculo errado',
    'Overlay / cartão',
    'Pagamento / key',
    'Câmera',
    'Outro',
  ];

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _sending = true);
    final auth = context.read<NexusAuthService>();
    final telemetry = NexusTelemetryService(auth);
    await telemetry.reportError(
      message: _message.text.trim(),
      screen: 'report_error',
      meta: {
        'kind': 'user_report',
        'category': _category,
        'appVersion': NexusAppInfo.versionLabel,
        'appBuild': NexusAppInfo.buildNumber,
        'userName': auth.user?.name,
        'userEmail': auth.user?.email,
      },
    );
    if (!mounted) return;
    setState(() => _sending = false);
    _message.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Enviado! Já aparece no seu painel admin em Erros.'),
      ),
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NexusColors.surface,
      appBar: AppBar(
        title: const Text('Reportar erro'),
        backgroundColor: Colors.transparent,
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const Text(
                'Conte o que aconteceu. A mensagem vai direto pro painel admin pra gente corrigir.',
                style: TextStyle(color: NexusColors.textMuted, height: 1.35),
              ),
              const SizedBox(height: 16),
              NexusGlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tipo',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories
                          .map(
                            (c) => ChoiceChip(
                              label: Text(c),
                              selected: _category == c,
                              onSelected: (_) => setState(() => _category = c),
                            ),
                          )
                          .toList(),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _message,
                      maxLines: 6,
                      maxLength: 800,
                      decoration: const InputDecoration(
                        labelText: 'Descreva o problema',
                        alignLabelWithHint: true,
                        hintText:
                            'Ex.: o cartão não apareceu na Uber, lucro veio errado…',
                      ),
                      validator: (v) {
                        final t = v?.trim() ?? '';
                        if (t.length < 8) {
                          return 'Escreva pelo menos uma frase curta';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.send_outlined),
                label: Text(_sending ? 'Enviando…' : 'Enviar para o painel'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => NexusSupport.openWhatsApp(
                  presetMessage: _message.text.trim().isEmpty
                      ? null
                      : 'Suporte Nexus: ${_message.text.trim()}',
                ),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Ou falar no WhatsApp'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
