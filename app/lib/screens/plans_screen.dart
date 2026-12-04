import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:nexus_driver/config/api_config.dart';
import 'package:nexus_driver/services/nexus_auth_service.dart';
import 'package:nexus_driver/services/nexus_entitlement_service.dart';
import 'package:nexus_driver/services/nexus_payment_service.dart';
import 'package:nexus_driver/state/nexus_app_state.dart';
import 'package:nexus_driver/theme/nexus_theme.dart';
import 'package:nexus_driver/widgets/nexus_glass_card.dart';
import 'package:provider/provider.dart';

class PlansScreen extends StatefulWidget {
  const PlansScreen({super.key});

  @override
  State<PlansScreen> createState() => _PlansScreenState();
}

class _PlansScreenState extends State<PlansScreen> {
  late final NexusPaymentService _payments;
  List<NexusPlan> _plans = [];
  Map<String, dynamic>? _subscription;
  bool _loading = true;
  String? _error;
  bool _showRenew = false;

  final _cpf = TextEditingController();
  final _licenseKey = TextEditingController();
  final _coupon = TextEditingController();
  bool _paying = false;
  bool _redeeming = false;
  NexusPixPayment? _pix;
  Timer? _poll;
  String? _selectedPlanId;

  final _money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
  final _date = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    _payments = NexusPaymentService(context.read<NexusAuthService>());
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cpf.dispose();
    _licenseKey.dispose();
    _coupon.dispose();
    super.dispose();
  }

  bool get _active => _subscription?['active'] == true;
  Map<String, dynamic>? get _sub =>
      _subscription?['subscription'] as Map<String, dynamic>?;

  String _formatExpiry(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '');
    if (dt == null) return raw?.toString() ?? '—';
    return _date.format(dt.toLocal());
  }

  /// Dias corridos restantes (não depende de abrir o app).
  int? _daysLeft() {
    final fromApi = _sub?['daysRemaining'];
    if (fromApi is num) return fromApi.toInt();
    final fromRoot = _subscription?['daysRemaining'];
    if (fromRoot is num) return fromRoot.toInt();
    final dt = DateTime.tryParse(_sub?['expiresAt']?.toString() ?? '');
    if (dt == null) return null;
    final ms = dt.toLocal().difference(DateTime.now()).inMilliseconds;
    if (ms <= 0) return 0;
    return (ms / (24 * 60 * 60 * 1000)).ceil();
  }

  Future<void> _syncEntitlement(Map<String, dynamic> body) async {
    final entitlement = context.read<NexusEntitlementService>();
    entitlement.applyServerStatus({
      ...body,
      'planActive': body['active'] == true || body['planActive'] == true,
      'banned': body['banned'] == true,
    });
    await context.read<NexusAppState>().applyEntitlement(
          allowed: entitlement.toolsAllowed,
          reason: entitlement.blockReason,
        );
  }

  Future<void> _redeemKey() async {
    final code = _licenseKey.text.trim();
    if (code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cole a key que você recebeu')),
      );
      return;
    }
    setState(() => _redeeming = true);
    try {
      final body = await _payments.redeemLicenseKey(code);
      if (!mounted) return;
      setState(() {
        _redeeming = false;
        _subscription = {
          'subscription': body['subscription'],
          'active': true,
        };
        _licenseKey.clear();
        _showRenew = false;
      });
      await _syncEntitlement({
        'subscription': body['subscription'],
        'active': true,
        'planActive': true,
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Key resgatada! Plano ativado.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _redeeming = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      List<NexusPlan> plans = const [];
      Map<String, dynamic>? sub;
      String? plansErr;
      try {
        plans = await _payments.fetchPlans();
      } catch (e) {
        plansErr = e.toString();
      }
      try {
        sub = await _payments.fetchSubscription();
      } catch (_) {
        /* assinatura opcional se plans ok */
      }
      if (!mounted) return;
      if (plans.isEmpty) {
        setState(() {
          _loading = false;
          _error =
              'Não foi possível carregar os planos.\nAPI: ${ApiConfig.baseUrl}${plansErr != null ? '\n$plansErr' : ''}';
        });
        return;
      }
      setState(() {
        // Plano grátis ativo → mostra só pagos pra renovar; senão mostra todos
        if (sub?['active'] == true && sub?['subscription']?['isTrial'] != true) {
          _plans = plans.where((p) => !p.isFree).toList();
        } else if (sub?['active'] == true) {
          // Em dias grátis: mostra plano atual + opções pagas
          _plans = plans.where((p) => !p.isFree).toList();
        } else {
          _plans = plans;
        }
        _subscription = sub;
        _loading = false;
        _selectedPlanId ??= () {
          final paid = plans.where((p) => !p.isFree);
          if (paid.isNotEmpty) return paid.first.id;
          return plans.isNotEmpty ? plans.first.id : null;
        }();
      });
      if (sub != null) await _syncEntitlement(Map<String, dynamic>.from(sub));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error =
            'Não foi possível carregar a assinatura.\nAPI: ${ApiConfig.baseUrl}\n$e';
      });
    }
  }

  NexusPlan? get _selected =>
      _plans.cast<NexusPlan?>().firstWhere(
            (p) => p?.id == _selectedPlanId,
            orElse: () => null,
          );

  Future<void> _buy() async {
    final plan = _selected;
    if (plan == null) return;

    setState(() => _paying = true);
    try {
      if (plan.isFree) {
        final body = await _payments.startTrial();
        if (!mounted) return;
        setState(() {
          _paying = false;
          _subscription = {
            'subscription': body['subscription'],
            'active': true,
          };
          _showRenew = false;
        });
        await _syncEntitlement({
          'subscription': body['subscription'],
          'active': true,
          'planActive': true,
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Teste grátis ativado')),
        );
        return;
      }

      final doc = _cpf.text.replaceAll(RegExp(r'\D'), '');
      if (doc.length != 11) {
        setState(() => _paying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Informe um CPF válido (11 dígitos)')),
        );
        return;
      }

      final auth = context.read<NexusAuthService>();
      final body = await _payments.createPix(
        planId: plan.id,
        payerDocument: doc,
        payerName: auth.user?.name,
        couponCode: _coupon.text.trim().isEmpty ? null : _coupon.text.trim(),
      );
      if (!mounted) return;
      if (body['freeViaCoupon'] == true) {
        setState(() {
          _paying = false;
          _subscription = {
            'subscription': body['subscription'],
            'active': true,
          };
          _showRenew = false;
          _pix = null;
        });
        await _syncEntitlement({
          'subscription': body['subscription'],
          'active': true,
          'planActive': true,
        });
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cupom aplicado — plano liberado')),
        );
        return;
      }
      final pix = NexusPixPayment.fromJson(
        body['payment'] as Map<String, dynamic>,
      );
      setState(() {
        _pix = pix;
        _paying = false;
      });
      _startPolling(pix.transactionId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _paying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  void _startPolling(String transactionId) {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) async {
      try {
        final body = await _payments.checkStatus(transactionId);
        final status =
            (body['payment'] as Map?)?['status']?.toString().toUpperCase();
        if (status == 'COMPLETO' || status == 'COMPLETED' || status == 'PAID') {
          _poll?.cancel();
          if (!mounted) return;
          setState(() {
            _pix = null;
            _subscription = {
              'subscription': body['subscription'],
              'active': true,
            };
            _showRenew = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Pagamento confirmado')),
          );
        }
      } catch (_) {}
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Tentar de novo')),
            ],
          ),
        ),
      );
    }

    // Cliente com plano ativo → conta, não vitrine
    if (_active && !_showRenew && _pix == null) {
      return _MemberView(
        planName: _sub?['planName']?.toString() ?? 'Plano Nexus',
        expiresLabel: _formatExpiry(_sub?['expiresAt']),
        daysLeft: _daysLeft(),
        isTrial: _sub?['isTrial'] == true,
        onRenew: () => setState(() => _showRenew = true),
      );
    }

    return _CheckoutView(
      title: _active ? 'Renovar ou mudar plano' : 'Assinatura',
      subtitle: _active
          ? 'Seu acesso atual continua até a data de vencimento.'
          : 'Escolha um plano ou resgate uma key.',
      showBack: _active,
      onBack: () => setState(() => _showRenew = false),
      licenseKey: _licenseKey,
      redeeming: _redeeming,
      onRedeem: _redeemKey,
      plans: _plans,
      selectedPlanId: _selectedPlanId,
      onSelect: (id) => setState(() => _selectedPlanId = id),
      money: _money,
      cpf: _cpf,
      coupon: _coupon,
      selected: _selected,
      paying: _paying,
      pix: _pix,
      onBuy: _paying || _pix != null ? null : _buy,
      onCopyPix: () {
        if (_pix?.copyPaste == null) return;
        Clipboard.setData(ClipboardData(text: _pix!.copyPaste!));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Código PIX copiado')),
        );
      },
    );
  }
}

class _MemberView extends StatelessWidget {
  const _MemberView({
    required this.planName,
    required this.expiresLabel,
    required this.daysLeft,
    required this.isTrial,
    required this.onRenew,
  });

  final String planName;
  final String expiresLabel;
  final int? daysLeft;
  final bool isTrial;
  final VoidCallback onRenew;

  @override
  Widget build(BuildContext context) {
    final days = daysLeft;
    final urgent = days != null && days <= 5;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        Text(
          'Minha assinatura',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          'Você já é cliente Nexus.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NexusColors.textMuted,
              ),
        ),
        const SizedBox(height: 20),
        NexusGlassCard(
          accent: NexusColors.neonGreen,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: NexusColors.neonGreen.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isTrial ? 'Dias grátis' : 'Ativo',
                      style: const TextStyle(
                        color: NexusColors.neonGreen,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Icon(Icons.verified, color: NexusColors.neonGreen),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                isTrial && !planName.toLowerCase().contains('grátis')
                    ? '7 dias grátis'
                    : planName,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                'Válido até $expiresLabel · dias corridos',
                style: const TextStyle(color: NexusColors.textMuted),
              ),
              if (days != null) ...[
                const SizedBox(height: 12),
                Text(
                  days < 0
                      ? 'Expirado'
                      : days == 0
                          ? 'Expira hoje'
                          : '$days dia${days == 1 ? '' : 's'} corridos restantes',
                  style: TextStyle(
                    color: urgent ? NexusColors.neonAmber : NexusColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Incluso no seu plano',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 10),
        const _Benefit(text: 'Copiloto com leitura de ofertas'),
        const _Benefit(text: 'Semáforo e metas personalizadas'),
        const _Benefit(text: 'Histórico e overlay configurável'),
        const _Benefit(text: 'Suporte via painel / key admin'),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: onRenew,
          child: Text(urgent ? 'Renovar agora' : 'Renovar ou mudar plano'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: onRenew,
          child: const Text('Tenho uma key para estender'),
        ),
      ],
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.check_circle_outline, size: 18, color: NexusColors.neonGreen),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class _CheckoutView extends StatelessWidget {
  const _CheckoutView({
    required this.title,
    required this.subtitle,
    required this.showBack,
    required this.onBack,
    required this.licenseKey,
    required this.redeeming,
    required this.onRedeem,
    required this.plans,
    required this.selectedPlanId,
    required this.onSelect,
    required this.money,
    required this.cpf,
    required this.coupon,
    required this.selected,
    required this.paying,
    required this.pix,
    required this.onBuy,
    required this.onCopyPix,
  });

  final String title;
  final String subtitle;
  final bool showBack;
  final VoidCallback onBack;
  final TextEditingController licenseKey;
  final bool redeeming;
  final VoidCallback onRedeem;
  final List<NexusPlan> plans;
  final String? selectedPlanId;
  final ValueChanged<String> onSelect;
  final NumberFormat money;
  final TextEditingController cpf;
  final TextEditingController coupon;
  final NexusPlan? selected;
  final bool paying;
  final NexusPixPayment? pix;
  final VoidCallback? onBuy;
  final VoidCallback onCopyPix;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      children: [
        if (showBack)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Voltar à assinatura'),
            ),
          ),
        Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
              ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: NexusColors.textMuted,
              ),
        ),
        const SizedBox(height: 16),
        NexusGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Resgatar key',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Código no formato NEXUS-XXXX-XXXX-XXXX',
                style: TextStyle(color: NexusColors.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: licenseKey,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'License key',
                  hintText: 'NEXUS-ABCD-EFGH-IJKL',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: redeeming ? null : onRedeem,
                child: redeeming
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Resgatar'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Planos',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
        const SizedBox(height: 10),
        ...plans.map((p) {
          final selectedNow = selectedPlanId == p.id;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: NexusGlassCard(
              accent: selectedNow ? NexusColors.neonCyan : null,
              onTap: () => onSelect(p.id),
              child: Row(
                children: [
                  Icon(
                    selectedNow ? Icons.radio_button_checked : Icons.radio_button_off,
                    color: selectedNow ? NexusColors.neonCyan : NexusColors.textMuted,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          p.description,
                          style: const TextStyle(
                            color: NexusColors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          p.isFree
                              ? 'Grátis · ${p.days} dias'
                              : '${money.format(p.amount)} · ${p.days} dias',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        if (!(selected?.isFree ?? false)) ...[
          const SizedBox(height: 4),
          NexusGlassCard(
            child: TextField(
              controller: cpf,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'CPF do pagador (PIX)',
                hintText: '00000000000',
              ),
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(11),
              ],
            ),
          ),
          const SizedBox(height: 10),
          NexusGlassCard(
            child: TextField(
              controller: coupon,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Cupom (opcional)',
                hintText: 'PRIMEIRA10',
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: onBuy,
          child: paying
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : Text(
                  (selected?.isFree ?? false) ? 'Ativar teste grátis' : 'Pagar com PIX',
                ),
        ),
        if (pix != null) ...[
          const SizedBox(height: 20),
          NexusGlassCard(
            accent: NexusColors.neonGreen,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'PIX · ${money.format(pix!.amount)}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Status: ${pix!.status}',
                  style: const TextStyle(color: NexusColors.textMuted),
                ),
                if (pix!.qrCodeBase64 != null) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: Image.memory(
                      base64Decode(
                        pix!.qrCodeBase64!.replaceFirst(
                          RegExp(r'^data:image/[^;]+;base64,'),
                          '',
                        ),
                      ),
                      width: 200,
                      height: 200,
                    ),
                  ),
                ],
                if (pix!.copyPaste != null) ...[
                  const SizedBox(height: 12),
                  SelectableText(
                    pix!.copyPaste!,
                    style: const TextStyle(fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: onCopyPix,
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('Copiar código PIX'),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  'Aguardando confirmação do pagamento…',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: NexusColors.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
