import 'package:flutter/material.dart';

import '../config.dart';
import '../servicos/compras.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Tela do Pet em Dia Plus — assinatura pela Google Play.
/// A compra é conferida no servidor (função validar-compra) antes de liberar.
class PlusTela extends StatefulWidget {
  const PlusTela({super.key});
  @override
  State<PlusTela> createState() => _PlusTelaState();
}

class _PlusTelaState extends State<PlusTela> {
  bool? _lojaOk;
  String? _comprando;
  bool _avulso = false; // false = renova sozinho; true = paga só 1 vez

  @override
  void initState() {
    super.initState();
    Compras.resultado.value = null;
    Compras.resultado.addListener(_aoMudar);
    Compras.carregar().then((ok) {
      if (mounted) setState(() => _lojaOk = ok);
    });
  }

  @override
  void dispose() {
    Compras.resultado.removeListener(_aoMudar);
    super.dispose();
  }

  void _aoMudar() {
    final r = Compras.resultado.value;
    if (!mounted || r == null) return;
    setState(() => _comprando = null);
    if (r == 'ok') {
      showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Plus liberado! ⭐'),
          content: const Text('Obrigado! Agora é tudo sem limite para o seu pet.',
              style: TextStyle(fontSize: 17)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Oba!'))],
        ),
      ).then((_) {
        if (mounted) Navigator.pop(context);
      });
    } else if (r == 'pendente') {
      avisar(context, 'Pagamento em análise pela Google. O Plus libera assim que for aprovado.');
    } else if (r.startsWith('erro')) {
      avisar(context, r.replaceFirst('erro: ', 'Não deu certo: '), erro: true);
    }
  }

  String _preco(String id, String reserva) => Compras.produtos[id]?.price ?? reserva;

  Widget _opcaoPagamento(bool avulso, String texto) {
    final on = _avulso == avulso;
    return Expanded(
      child: GestureDetector(
        onTap: _comprando != null ? null : () => setState(() => _avulso = avulso),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
          decoration: BoxDecoration(
            color: on ? Cores.branco : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(texto,
              textAlign: TextAlign.center,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: on ? Cores.verde : Cores.branco)),
        ),
      ),
    );
  }

  Future<void> _assinar(String id) async {
    if (_lojaOk != true) {
      avisar(context, 'A loja da Google não respondeu. Confira a internet e tente de novo.', erro: true);
      Compras.carregar().then((ok) {
        if (mounted) setState(() => _lojaOk = ok);
      });
      return;
    }
    setState(() => _comprando = id);
    try {
      await Compras.comprar(id);
    } catch (e) {
      if (mounted) {
        setState(() => _comprando = null);
        avisar(context, motivoErro(e, 'abrir o pagamento'), erro: true);
      }
    }
  }

  static const _beneficios = [
    ('🐾', 'Pets ilimitados'),
    ('🏷️', 'QR de perdido na coleira'),
    ('📄', 'Carteirinha em PDF pro hotel e vet'),
    ('🩺', 'Consultas, exames e receitas com fotos'),
    ('👨‍👩‍👧', 'Família recebe os avisos (cascata)'),
    ('🎁', 'Plus grátis para 1 pessoa da família'),
    ('🥣', 'Estoque de ração com aviso'),
    ('⏰', 'Lembretes ilimitados'),
    ('🔔', 'Histórico de avisos (não perde nada)'),
    ('📍', 'Promoções de parceiros perto de você'),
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
        const Text('Como prefere pagar?',
            textAlign: TextAlign.center,
            style: TextStyle(color: Cores.branco, fontSize: 18, fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            _opcaoPagamento(false, '🔁 Renova sozinho'),
            _opcaoPagamento(true, '💳 Pagar só 1 vez'),
          ]),
        ),
        const SizedBox(height: 10),
        Text(
            _avulso
                ? 'Paga uma vez e usa até o fim do período. Não renova e não precisa cancelar. A gente avisa 3 dias antes de vencer.'
                : 'Não precisa lembrar de pagar. Cancele quando quiser em Google Play → Assinaturas.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xDDFFFFFF), fontSize: 14)),
        const SizedBox(height: 14),
        if (!_avulso) ...[
          BotaoGrande('Anual · ${_preco(Compras.anual, precoPlusAnual)} (economize 49%)',
              altura: 76,
              carregando: _comprando == Compras.anual,
              aoApertar: _comprando != null ? null : () => _assinar(Compras.anual)),
          const SizedBox(height: 12),
          BotaoGrande('Mensal · ${_preco(Compras.mensal, precoPlusMensal)}',
              cor: Cores.branco,
              corTexto: Cores.verde,
              carregando: _comprando == Compras.mensal,
              aoApertar: _comprando != null ? null : () => _assinar(Compras.mensal)),
        ] else ...[
          BotaoGrande('1 ano · ${_preco(Compras.anualAvulso, 'R\$ 59,90')} (pagamento único)',
              altura: 76,
              carregando: _comprando == Compras.anualAvulso,
              aoApertar: _comprando != null ? null : () => _assinar(Compras.anualAvulso)),
          const SizedBox(height: 12),
          BotaoGrande('1 mês · ${_preco(Compras.mensalAvulso, 'R\$ 9,90')} (pagamento único)',
              cor: Cores.branco,
              corTexto: Cores.verde,
              carregando: _comprando == Compras.mensalAvulso,
              aoApertar: _comprando != null ? null : () => _assinar(Compras.mensalAvulso)),
        ],
        const SizedBox(height: 6),
        TextButton(
          onPressed: () {
            avisar(context, 'Procurando sua assinatura…');
            Compras.restaurar();
          },
          child: Text(_avulso ? 'Já paguei — restaurar compra' : 'Já assinei — restaurar compra',
              style: const TextStyle(
                  color: Cores.branco, fontSize: 16, decoration: TextDecoration.underline,
                  decorationColor: Cores.branco)),
        ),
        const Text('Grátis: 1 pet, carteirinha e 1 lembrete.',
            textAlign: TextAlign.center, style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 15)),
      ]),
    );
  }
}
