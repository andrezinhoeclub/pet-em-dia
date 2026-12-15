import 'package:flutter/material.dart';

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
import 'indicar_lugar_tela.dart';
import 'perdido_tela.dart';
import 'plus_tela.dart';

/// TELA 1 — Início / Hoje.
class HojeTela extends StatelessWidget {
  final Pet pet;
  final List<Pet> pets;
  final void Function(int aba) irPara;
  const HojeTela({super.key, required this.pet, this.pets = const [], required this.irPara});

  Widget _trocaPet() => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final p in pets)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Material(
                  color: Cores.branco,
                  shape: StadiumBorder(
                      side: BorderSide(color: p.id == pet.id ? Cores.laranja : Colors.transparent, width: 2.5)),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: () => estado.escolherPet(p.id),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 14, 4),
                      child: Row(children: [
                        ClipOval(child: SizedBox(width: 38, height: 38, child: FotoPet(p, tamanho: 38))),
                        const SizedBox(width: 8),
                        Text(p.nome,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: p.id == pet.id ? Cores.verde : Colors.black54)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );

  Widget _atalho(BuildContext context, String texto, Color fundo, bool contorno, Widget Function() tela) =>
      Material(
        color: fundo,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: contorno ? const BorderSide(color: Color(0xFFD32F2F), width: 2) : BorderSide.none),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => tela())),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(texto,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFFD32F2F))),
          ),
        ),
      );

  Widget _hojePara(BuildContext context, List<ItemStatus> itens) {
    Color cor(NivelStatus n) => switch (n) {
          NivelStatus.ok => Cores.verdeOk,
          NivelStatus.aviso => const Color(0xFFFFA000),
          NivelStatus.alerta => Cores.vermelho,
        };
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Hoje para ${pet.oNome}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
        const SizedBox(height: 4),
        if (itens.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Cadastre vacinas e lembretes para o app cuidar com você. 🐾',
                style: TextStyle(fontSize: 16, color: Colors.black54)),
          ),
        for (final i in itens.take(3))
          InkWell(
            onTap: () => irPara(i.aba),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Container(width: 14, height: 14, decoration: BoxDecoration(color: cor(i.nivel), shape: BoxShape.circle)),
                const SizedBox(width: 12),
                Expanded(child: Text(i.texto, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
                if (i.lembrete != null)
                  FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: Cores.laranja,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        visualDensity: VisualDensity.compact),
                    onPressed: () async {
                      try {
                        await repo.jaDei(pet.id, i.lembrete!, estado.nomeUsuario);
                        if (context.mounted) avisar(context, 'Anotado! 🐾');
                      } catch (e) {
                        if (context.mounted) avisar(context, motivoErro(e, 'marcar'), erro: true);
                      }
                    },
                    child: const Text('Já cuidei', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
              ]),
            ),
          ),
        if (itens.length > 3)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _oQueFalta(context, itens),
              child: Text('Ver tudo (${itens.length}) ›',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFFB55400))),
            ),
          ),
      ]),
    );
  }

  @override
  /// Teste grátis do Plus: mostra quantos dias faltam.
  Widget _cartaoTeste(BuildContext context, int dias) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFE8F5E9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFA5D6A7), width: 2),
        ),
        child: Row(children: [
          const Text('🎁', style: TextStyle(fontSize: 30)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
                dias == 1 ? 'Último dia do seu Plus grátis!' : 'Plus grátis: faltam $dias dias',
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: Color(0xFF1B5E20))),
          ),
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela())),
            child: const Text('Ver planos', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ]),
      );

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
            return ListView(padding: const EdgeInsets.all(16), children: [
              if (pets.length > 1) _trocaPet(),
              _cabecalho(),
              const SizedBox(height: 12),
              GuiaPrimeiroUso(
                temCuidado: (sv.data ?? []).isNotEmpty || (sl.data ?? []).isNotEmpty,
                temFamilia: pet.familia.length > 1,
                irPara: irPara,
              ),
              Row(children: [
                Expanded(
                  child: _atalho(context, '🆘 Sumiu', const Color(0xFFFFEBEE), false,
                      () => estado.plus ? PerdidoTela(pet: pet) : const PlusTela()),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _atalho(context, '🚨 Emergência', Cores.branco, true, () => EmergenciaTela(pet: pet)),
                ),
              ]),
              const SizedBox(height: 12),
              if (estado.diasDeTeste != null) _cartaoTeste(context, estado.diasDeTeste!),
              CartaoIndicar(nomePet: pet.doNome),
              _hojePara(context, itens),
            ]);
          },
        ),
      ),
    );
  }

  Widget _cabecalho() => ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: SizedBox(
          height: 150,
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
    final hoje = itens;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Tudo ${pet.doNome}',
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

