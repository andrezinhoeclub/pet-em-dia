import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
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
  // Pagamento único (plano pré-pago da Google): paga 1 vez, não renova.
  static const mensalAvulso = 'plus_mensal:avulso';
  static const anualAvulso = 'plus_anual:avulso';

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
        final c = _chave(p);
        if (c != null) produtos.putIfAbsent(c, () => p);
      }
      return produtos.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Cada assinatura tem 2 planos básicos na Google: o que renova sozinho
  /// (ex.: "mensal") e o pré-pago (ex.: "mensal-avulso"). Ofertas promocionais ficam de fora.
  static String? _chave(ProductDetails p) {
    if (p is GooglePlayProductDetails) {
      final i = p.subscriptionIndex;
      final ofertas = p.productDetails.subscriptionOfferDetails;
      if (i != null && ofertas != null && i < ofertas.length) {
        final o = ofertas[i];
        if (o.offerId != null) return null;
        return o.basePlanId.contains('avulso') ? '${p.id}:avulso' : p.id;
      }
    }
    return p.id;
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
      if (plus && dados['avulso'] == true && dados['ate'] is String) {
        await repo.guardarVencimentoAvulso(DateTime.tryParse(dados['ate'] as String));
      } else if (plus) {
        await repo.guardarVencimentoAvulso(null);
      }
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
