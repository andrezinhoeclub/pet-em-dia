import 'package:flutter/material.dart';

import '../config.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Tela do Pet em Dia Plus.
///
/// IMPORTANTE: na Play Store e na App Store, assinatura digital TEM que ser
/// cobrada pela loja (Google Play Billing / Apple). A compra dentro do app
/// é a próxima etapa (pacote in_app_purchase + validação na Cloud Function).
/// Enquanto isso, o plano é liberado pelo campo usuarios/{uid}.plano = 'plus'
/// (só o administrador ou a Cloud Function conseguem mudar).
class PlusTela extends StatelessWidget {
  const PlusTela({super.key});

  static const _beneficios = [
    ('🐾', 'Pets ilimitados'),
    ('🏷️', 'QR de perdido na coleira'),
    ('📄', 'Carteirinha em PDF pro hotel e vet'),
    ('👨‍👩‍👧', 'Família recebe os avisos (cascata)'),
    ('🎁', 'Plus grátis para 1 pessoa da família'),
    ('🥣', 'Estoque de ração com aviso'),
    ('💬', 'Lembrete também no WhatsApp'),
    ('⏰', 'Lembretes ilimitados'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Cores.verde,
      appBar: AppBar(title: const Text('Pet em Dia Plus')),
      body: ListView(padding: const EdgeInsets.all(22), children: [
        const Center(child: LogoPetEmDia(tamanho: 80)),
        const SizedBox(height: 14),
        const Text('Tudo do seu pet,\nsem limite',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.branco, fontSize: 30, fontWeight: FontWeight.w900)),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(children: [
              for (final (e, t) in _beneficios)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Text(e, style: const TextStyle(fontSize: 26)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(t,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        BotaoGrande('Anual · $precoPlusAnual (economize 28%)',
            altura: 76, aoApertar: () => _assinar(context, 'anual')),
        const SizedBox(height: 12),
        BotaoGrande('Mensal · $precoPlusMensal',
            cor: Cores.branco, corTexto: Cores.verde, aoApertar: () => _assinar(context, 'mensal')),
        const SizedBox(height: 14),
        const Text('Grátis: 1 pet, carteirinha e 1 lembrete.',
            textAlign: TextAlign.center, style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 16)),
      ]),
    );
  }

  void _assinar(BuildContext context, String plano) {
    // PRÓXIMA ETAPA: compra pelo Google Play / App Store (in_app_purchase).
    // Não cobre por link externo (WhatsApp, Pix): a Play Store recusa o app.
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quase lá!'),
        content: Text('A assinatura $plano pelo Google Play chega na próxima versão.',
            style: const TextStyle(fontSize: 17)),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ok')),
        ],
      ),
    );
  }
}
