import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'plus_tela.dart';

/// Sininho 🔔: avisos que chegaram (pet achado para todos; o resto no Plus).
class AvisosTela extends StatefulWidget {
  const AvisosTela({super.key});
  @override
  State<AvisosTela> createState() => _AvisosTelaState();
}

class _AvisosTelaState extends State<AvisosTela> {
  late Future<Map<String, dynamic>> _dados = repo.meusAvisos();

  @override
  void initState() {
    super.initState();
    _dados.then((_) async {
      await repo.marcarAvisosLidos();
      Notificacoes.naoLidos.value = 0;
    }).catchError((_) {});
  }

  String _quando(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return '';
    final hoje = DateTime.now();
    final h = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    if (d.year == hoje.year && d.month == hoje.month && d.day == hoje.day) return 'Hoje às $h';
    final ontem = hoje.subtract(const Duration(days: 1));
    if (d.year == ontem.year && d.month == ontem.month && d.day == ontem.day) return 'Ontem às $h';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} às $h';
  }

  Widget _botao(String texto, Color fundo, Color cor, VoidCallback aoApertar) => Expanded(
        child: SizedBox(
          height: 48,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: fundo,
                foregroundColor: cor,
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            onPressed: aoApertar,
            child: FittedBox(
                child: Text(texto, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
          ),
        ),
      );

  Widget _cartao(Map a) {
    final achado = a['tipo'] == 'achado';
    final promo = a['tipo'] == 'promo';
    final fone = '${a['telefone'] ?? ''}'.replaceAll(RegExp(r'[^\d]'), '');
    final zap = fone.isEmpty ? '' : (fone.startsWith('55') || fone.length > 11 ? fone : '55$fone');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: achado ? const Color(0xFFFFF3E6) : Cores.branco,
          borderRadius: BorderRadius.circular(20),
          border: achado ? Border.all(color: Cores.laranja, width: 2) : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${a['titulo']}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Cores.verde)),
            ),
            if (a['lido'] != true)
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(color: Color(0xFFE53935), shape: BoxShape.circle),
              ),
          ]),
          const SizedBox(height: 4),
          if ('${a['corpo'] ?? ''}'.isNotEmpty)
            Text('${a['corpo']}', style: const TextStyle(fontSize: 16, color: Colors.black87)),
          if (fone.isNotEmpty) ...[
            const SizedBox(height: 4),
            SelectableText('📞 ${a['telefone']}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
          const SizedBox(height: 4),
          Text(_quando('${a['criado_em']}'), style: const TextStyle(fontSize: 14, color: Colors.black54)),
          if (achado && fone.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              _botao('📞 Ligar', Cores.verde, Cores.branco, () => launchUrl(Uri.parse('tel:+$zap'))),
              const SizedBox(width: 10),
              _botao('💬 WhatsApp', const Color(0xFF25D366), Cores.branco,
                  () => launchUrl(Uri.parse('https://wa.me/$zap'), mode: LaunchMode.externalApplication)),
            ]),
          ],
          if (promo) ...[
            const SizedBox(height: 10),
            Row(children: [
              _botao('🏷️ Ver promoção', Cores.laranja, Cores.branco, () {
                Notificacoes.abaPedida.value = 4;
                Navigator.pop(context);
              }),
            ]),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Avisos')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _dados,
        builder: (context, snap) {
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(motivoErro(snap.error!, 'carregar os avisos'),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 17)),
                const SizedBox(height: 16),
                BotaoGrande('Tentar de novo',
                    aoApertar: () => setState(() => _dados = repo.meusAvisos())),
              ]),
            );
          }
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final d = snap.data!;
          final lista = (d['avisos'] as List? ?? []).cast<Map>();
          final plus = d['plus'] == true;
          final escondidos = (d['escondidos'] as num? ?? 0).toInt();
          return RefreshIndicator(
            onRefresh: () async {
              final f = repo.meusAvisos();
              setState(() => _dados = f);
              await f;
            },
            child: ListView(padding: const EdgeInsets.all(16), children: [
              if (lista.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Text('Nenhum aviso por aqui. 🐾',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 18, color: Colors.black54)),
                ),
              for (final a in lista) _cartao(a),
              if (!plus)
                GestureDetector(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela())),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: const Color(0xFFEDEDED), borderRadius: BorderRadius.circular(20)),
                    child: Row(children: [
                      const Text('🔒', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                            escondidos > 0
                                ? 'Histórico de avisos no Plus\n$escondidos aviso(s) guardados para você'
                                : 'Histórico de avisos no Plus\nPet achado, família, remédios e promoções',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                      const Icon(Icons.chevron_right),
                    ]),
                  ),
                ),
              const SizedBox(height: 8),
              if (plus)
                const Text('Os avisos ficam guardados por até 30 dias.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black45)),
            ]),
          );
        },
      ),
    );
  }
}
