import 'package:flutter/material.dart';

import '../logica/racas.dart';
import '../logica/status.dart';
import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'configuracoes_tela.dart';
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
