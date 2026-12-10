import 'package:flutter/material.dart';

import '../logica/racas.dart';
import '../logica/status.dart';
import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../servicos/notificacoes.dart';
import 'avisos_tela.dart';
import '../servicos/estado_app.dart';
import 'configuracoes_tela.dart';
import 'emergencia_tela.dart';
import 'estoque_tela.dart';
import 'memorias_tela.dart';
import 'perdido_tela.dart';
import 'peso_tela.dart';
import 'plus_tela.dart';
import 'sintomas_tela.dart';
import 'qr_perdido_tela.dart';

/// TELA 1 — Início / Hoje.
class HojeTela extends StatelessWidget {
  final Pet pet;
  final void Function(int aba) irPara;
  const HojeTela({super.key, required this.pet, required this.irPara});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          LogoPetEmDia(tamanho: 36),
          SizedBox(width: 10),
          Text('Pet em Dia'),
        ]),
        actions: [
          ValueListenableBuilder<int>(
            valueListenable: Notificacoes.naoLidos,
            builder: (context, n, _) => IconButton(
              tooltip: 'Avisos',
              onPressed: () =>
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AvisosTela())),
              icon: Badge(
                isLabelVisible: n > 0,
                label: Text(n > 9 ? '9+' : '$n'),
                backgroundColor: const Color(0xFFE53935),
                child: const Icon(Icons.notifications_rounded, size: 30),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Configurações',
            icon: const Icon(Icons.settings, size: 28),
            onPressed: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const ConfiguracoesTela())),
          ),
        ],
      ),
      body: StreamBuilder<List<Vacina>>(
        stream: repo.vacinas(pet.id),
        builder: (context, sv) => StreamBuilder<List<Lembrete>>(
          stream: repo.lembretes(pet.id),
          builder: (context, sl) {
            final itens = calcularStatus(sv.data ?? [], sl.data ?? []);
            final avisos = avisosDaRaca(pet.raca, pet.pesoKg, pet.ehCachorro);
            return ListView(padding: const EdgeInsets.all(16), children: [
              _cabecalho(),
              const SizedBox(height: 14),
              GuiaPrimeiroUso(
                temCuidado: (sv.data ?? []).isNotEmpty || (sl.data ?? []).isNotEmpty,
                temFamilia: pet.familia.length > 1,
                irPara: irPara,
              ),
              for (final i in itens.take(3)) ...[
                CardStatus(i.nivel, i.texto, aoTocar: () => irPara(i.aba)),
                const SizedBox(height: 10),
              ],
              if (itens.length > 3)
                TextButton(
                  onPressed: () => irPara(3),
                  child: Text('Ver mais ${itens.length - 3} itens',
                      style: const TextStyle(fontSize: 17)),
                ),
              for (final a in avisos)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(14)),
                    child: Text('⚠️ $a',
                        style: const TextStyle(fontSize: 15, color: Color(0xFF6B5200))),
                  ),
                ),
              const SizedBox(height: 14),
              BotaoGrande('O que falta hoje?',
                  altura: 88, aoApertar: () => _oQueFalta(context, itens)),
              const SizedBox(height: 12),
              BotaoGrande('Plaquinha QR de perdido',
                  icone: Icons.qr_code_2,
                  cor: Cores.verde,
                  contorno: true,
                  aoApertar: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => QrPerdidoTela(pet: pet)))),
              const SizedBox(height: 18),
              MaisCuidados(pet: pet),
            ]);
          },
        ),
      ),
    );
  }

  Widget _cabecalho() => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 220,
          child: Stack(fit: StackFit.expand, children: [
            FotoPet(pet, tamanho: 600, redonda: false),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xCC000000)],
                ),
              ),
            ),
            Positioned(
              left: 18,
              bottom: 14,
              right: 18,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(pet.nome,
                    style: const TextStyle(
                        color: Cores.branco, fontSize: 32, fontWeight: FontWeight.w900)),
                Text('${pet.ehCachorro ? 'Cachorro' : 'Gato'} · ${pet.raca} · ${pet.idadeTexto}',
                    style: const TextStyle(
                        color: Cores.branco, fontSize: 16, fontWeight: FontWeight.w600)),
              ]),
            ),
          ]),
        ),
      );

  void _oQueFalta(BuildContext context, List<ItemStatus> itens) {
    final hoje = itens.where((i) => i.fazHoje).toList();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Hoje para o ${pet.nome}',
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            if (hoje.isEmpty)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text('Tudo em dia hoje! 🎉',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              )
            else
              for (final i in hoje) ...[
                CardStatus(i.nivel, i.texto, aoTocar: () {
                  Navigator.pop(ctx);
                  irPara(i.aba);
                }),
                const SizedBox(height: 10),
              ],
            const SizedBox(height: 8),
            BotaoGrande('Fechar', cor: Cores.verde, aoApertar: () => Navigator.pop(ctx)),
          ]),
        ),
      ),
    );
  }
}

/// Primeiro uso guiado: pet → primeiro cuidado → família. Some quando
/// termina ou quando a pessoa toca em "Fazer depois".
class GuiaPrimeiroUso extends StatefulWidget {
  final bool temCuidado;
  final bool temFamilia;
  final void Function(int aba) irPara;
  const GuiaPrimeiroUso(
      {super.key, required this.temCuidado, required this.temFamilia, required this.irPara});
  @override
  State<GuiaPrimeiroUso> createState() => _GuiaPrimeiroUsoState();
}

class _GuiaPrimeiroUsoState extends State<GuiaPrimeiroUso> {
  late bool _fechado = repo.guiaFechado;

  @override
  Widget build(BuildContext context) {
    if (_fechado || (widget.temCuidado && widget.temFamilia)) return const SizedBox.shrink();
    final passo2 = !widget.temCuidado;
    Widget item(bool feito, String texto) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Text(feito ? '✅' : '⬜', style: const TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(texto,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: feito ? FontWeight.w500 : FontWeight.w800,
                      color: feito ? Colors.black45 : Colors.black87,
                      decoration: feito ? TextDecoration.lineThrough : null)),
            ),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
        decoration: BoxDecoration(
          color: Cores.branco,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: const Color(0xFFFFD9B3), width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('🐾 Vamos deixar tudo pronto',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Cores.verde)),
          const SizedBox(height: 4),
          const Text('Em 1 minuto o Pet em Dia já avisa você das vacinas e cuidados.',
              style: TextStyle(fontSize: 15, color: Colors.black54)),
          const SizedBox(height: 10),
          item(true, '1. Cadastrar o pet'),
          item(widget.temCuidado, '2. Primeira vacina ou lembrete'),
          item(widget.temFamilia, '3. Chamar a família'),
          const SizedBox(height: 10),
          BotaoGrande(passo2 ? 'Cadastrar primeira vacina' : 'Chamar a família',
              aoApertar: () => widget.irPara(passo2 ? 2 : 1)),
          TextButton(
            onPressed: () {
              repo.fecharGuia();
              setState(() => _fechado = true);
            },
            child: const Text('Fazer depois', style: TextStyle(fontSize: 16, color: Colors.black54)),
          ),
        ]),
      ),
    );
  }
}

/// Atalhos dos cuidados extras. Emergência é para todos; o resto é do Plus.
class MaisCuidados extends StatelessWidget {
  final Pet pet;
  const MaisCuidados({super.key, required this.pet});

  @override
  Widget build(BuildContext context) {
    final itens = <(String, String, bool, Widget Function())>[
      ('🆘', 'Meu pet sumiu!', true, () => PerdidoTela(pet: pet)),
      ('🚨', 'Emergência', false, () => EmergenciaTela(pet: pet)),
      ('⚖️', 'Peso', true, () => PesoTela(pet: pet)),
      ('🤒', 'Diário de saúde', true, () => SintomasTela(pet: pet)),
      ('📦', 'Estoque e gastos', true, () => EstoqueTela(pet: pet)),
      ('📅', 'Memórias e viagem', true, () => MemoriasTela(pet: pet)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Mais cuidados',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
      const SizedBox(height: 10),
      GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
        children: [
          for (final i in itens)
            Material(
              color: i.$1 == '🆘' ? const Color(0xFFFFEBEE) : Cores.branco,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => (i.$3 && !estado.plus) ? const PlusTela() : i.$4())),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(i.$1, style: const TextStyle(fontSize: 34)),
                    const SizedBox(height: 4),
                    Text(i.$2,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: i.$1 == '🆘' ? const Color(0xFFD32F2F) : Cores.verde)),
                    if (i.$3 && !estado.plus)
                      const Text('🔒 Plus', style: TextStyle(fontSize: 12, color: Colors.black45)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    ]);
  }
}
