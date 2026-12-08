import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'estado_app.dart';
import 'repositorio.dart';

/// Assinatura do Plus pela Google Play.
/// 1) O app abre a tela de pagamento da Google.
/// 2) A Google devolve um "recibo".
/// 3) A função validar-compra (Supabase) confere o recibo direto com a
///    Google e libera o Plus até o vencimento. Nada é liberado só pelo app.
class Compras {
  static const mensal = 'plus_mensal';
  static const anual = 'plus_anual';

  static final _iap = InAppPurchase.instance;
  static StreamSubscription<List<PurchaseDetails>>? _sub;
  static final Map<String, ProductDetails> produtos = {};

  /// Recado para a tela do Plus: 'ok', 'pendente', 'erro: ...' ou null.
  static final resultado = ValueNotifier<String?>(null);

  static void iniciar() {
    _sub ??= _iap.purchaseStream.listen(_tratar, onError: (_) {});
  }

  /// Busca preços na Google. false = loja indisponível ou produtos não criados.
  static Future<bool> carregar() async {
    try {
      if (!await _iap.isAvailable()) return false;
      final r = await _iap.queryProductDetails({mensal, anual});
      for (final p in r.productDetails) {
        produtos.putIfAbsent(p.id, () => p);
      }
      return produtos.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static Future<void> comprar(String id) async {
    final p = produtos[id];
    if (p == null) throw Exception('Plano ainda não disponível na loja.');
    resultado.value = null;
    await _iap.buyNonConsumable(
      purchaseParam: PurchaseParam(productDetails: p, applicationUserName: repo.uid),
    );
  }

  /// "Já assinei": pede à Google as assinaturas ativas desta conta Google.
  /// Também roda ao abrir o app, para renovar a data do Plus sozinho.
  static Future<void> restaurar() async {
    try {
      if (await _iap.isAvailable()) await _iap.restorePurchases(applicationUserName: repo.uid);
    } catch (_) {}
  }

  static Future<void> _tratar(List<PurchaseDetails> lista) async {
    for (final p in lista) {
      switch (p.status) {
        case PurchaseStatus.pending:
          resultado.value = 'pendente';
        case PurchaseStatus.error:
          resultado.value = 'erro: ${p.error?.message ?? 'a compra não foi concluída'}';
        case PurchaseStatus.canceled:
          resultado.value = null;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final ok = await _validar(p);
          if (p.status == PurchaseStatus.purchased || ok) {
            resultado.value = ok ? 'ok' : 'erro: não conseguimos confirmar o pagamento. Toque em "Já assinei".';
          }
      }
      if (p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (_) {}
      }
    }
  }

  static Future<bool> _validar(PurchaseDetails p) async {
    try {
      final r = await Supabase.instance.client.functions.invoke('validar-compra', body: {
        'token': p.verificationData.serverVerificationData,
        'produto': p.productID,
      });
      final dados = r.data is Map ? Map<String, dynamic>.from(r.data as Map) : const {};
      final plus = dados['plus'] == true;
      if (plus) {
        final plano = await repo.meuPlano();
        if (plano != null) estado.aplicarPlano(plano);
      }
      return plus;
    } catch (_) {
      return false;
    }
  }
}
