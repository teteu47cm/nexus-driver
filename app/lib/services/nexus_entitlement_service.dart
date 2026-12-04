import 'package:flutter/foundation.dart';

/// Espelho do direito de uso (plano/trial/ban) vindo do heartbeat/API.
class NexusEntitlementService extends ChangeNotifier {
  bool checked = false;
  bool planActive = false;
  bool banned = false;
  String? banReason;
  Map<String, dynamic>? subscription;
  Map<String, dynamic>? pendingNotice;

  /// true só depois do 1º sync; até lá não trava o motor pra não matar sessão offline.
  bool get toolsAllowed => !checked || (planActive && !banned);

  String? get blockReason {
    if (banned) return banReason?.trim().isNotEmpty == true
        ? banReason
        : 'Sua conta foi suspensa. Fale com o suporte.';
    if (checked && !planActive) {
      final freeDays = subscription?['isTrial'] == true ||
          subscription?['planId']?.toString() == 'free';
      return freeDays
          ? 'Seus dias grátis acabaram (dias corridos). Assine um plano para usar as ferramentas.'
          : 'Seu plano acabou (dias corridos). Renove para voltar a usar o copiloto e as ferramentas.';
    }
    return null;
  }

  void applyServerStatus(Map<String, dynamic> body) {
    final wasActive = planActive && !banned;
    banned = body['banned'] == true;
    banReason = body['banReason']?.toString();
    planActive = body['planActive'] == true;
    final sub = body['subscription'];
    if (sub is Map) {
      subscription = Map<String, dynamic>.from(sub);
    } else if (body.containsKey('subscription')) {
      subscription = null;
    }
    final notice = body['notice'];
    if (notice is Map) {
      pendingNotice = Map<String, dynamic>.from(notice);
    } else {
      pendingNotice = null;
    }

    // Se perdeu plano e o servidor não mandou notice, cria aviso local.
    if (checked && wasActive && !toolsAllowed && pendingNotice == null) {
      pendingNotice = {
        'type': banned ? 'ban' : 'expired',
        'title': banned ? 'Conta suspensa' : 'Acesso encerrado',
        'message': blockReason ?? 'Ferramentas desativadas.',
      };
    }

    checked = true;
    notifyListeners();
  }

  Map<String, dynamic>? takeNotice() {
    final n = pendingNotice;
    pendingNotice = null;
    return n;
  }

  void clear() {
    checked = false;
    planActive = false;
    banned = false;
    banReason = null;
    subscription = null;
    pendingNotice = null;
    notifyListeners();
  }
}
