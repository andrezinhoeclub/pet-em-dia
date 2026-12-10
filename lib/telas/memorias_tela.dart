import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Banho e tosa por raça (referência para o tutor ajustar com o petshop).
(int, int?) banhoDaRaca(Pet pet) {
  if (!pet.ehCachorro) return (60, null);
  final r = pet.raca.toLowerCase();
  const tosa = ['poodle', 'shih', 'york', 'lhasa', 'maltês', 'schnauzer', 'spitz', 'lulu', 'bichon', 'cocker'];
  const curto = ['pinscher', 'pug', 'boxer', 'pit', 'dachshund', 'salsicha', 'beagle', 'bulldog', 'buldogue', 'rottweiler'];
  if (tosa.any(r.contains)) return (15, 45);
  if (curto.any(r.contains)) return (30, null);
  if (r.contains('golden') || r.contains('husky') || r.contains('border') || r.contains('pastor')) return (30, 90);
  return (30, null);
}

String _tempo(Duration d) {
  final dias = d.inDays;
  if (dias < 31) return dias <= 1 ? '1 dia' : '$dias dias';
  final meses = (dias / 30.4).floor();
  if (meses < 12) return meses == 1 ? '1 mês' : '$meses meses';
  final anos = (dias / 365.25).floor();
  return anos == 1 ? '1 ano' : '$anos anos';
}

/// 📅 Memórias, banho por raça e checklist de viagem.
class MemoriasTela extends StatefulWidget {
  final Pet pet;
  const MemoriasTela({super.key, required this.pet});
  @override
  State<MemoriasTela> createState() => _MemoriasTelaState();
}

class _MemoriasTelaState extends State<MemoriasTela> {
  final _card = GlobalKey();
  List<Vacina> _vacinas = const [];
  List<Lembrete> _lembretes = const [];
  Set<String> _marcados = {};
  SharedPreferences? _prefs;

  String get _chave => 'viagem_${widget.pet.id}';

  @override
  void initState() {
    super.initState();
    repo.vacinas(widget.pet.id).first.then((v) {
      if (mounted) setState(() => _vacinas = v);
    }).catchError((_) {});
    repo.lembretes(widget.pet.id).first.then((l) {
      if (mounted) setState(() => _lembretes = l);
    }).catchError((_) {});
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() {
        _prefs = p;
        _marcados = (p.getStringList(_chave) ?? []).toSet();
      });
    });
  }

  // Memória do dia (a mais especial que houver)
  (String, String) _memoria() {
    final pet = widget.pet;
    final hoje = DateTime.now();
    final n = pet.nascimento;
    if (n.month == hoje.month && n.day == hoje.day && hoje.year > n.year) {
      final anos = hoje.year - n.year;
      return ('🎂', 'Hoje o ${pet.nome} faz $anos ${anos == 1 ? 'ano' : 'anos'}!');
    }
    final aplicadas = _vacinas.where((v) => v.dataAplicada != null).toList()
      ..sort((a, b) => a.dataAplicada!.compareTo(b.dataAplicada!));
    if (aplicadas.isNotEmpty) {
      final p = aplicadas.first;
      return ('💉', 'Há ${_tempo(hoje.difference(p.dataAplicada!))}, o ${pet.nome} tomou a primeira vacina (${p.nome}).');
    }
    var prox = DateTime(hoje.year, n.month, n.day);
    if (prox.isBefore(DateTime(hoje.year, hoje.month, hoje.day))) prox = DateTime(hoje.year + 1, n.month, n.day);
    return ('🐾', 'O ${pet.nome} tem ${pet.idadeTexto} de muito amor. Faltam ${prox.difference(hoje).inDays + 1} dias para o aniversário!');
  }

  Future<void> _compartilhar() async {
    try {
      final caixa = _card.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await caixa.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final arq = File('${Directory.systemTemp.path}/memoria-${widget.pet.nome}.png');
      await arq.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
          files: [XFile(arq.path)], text: '${_memoria().$2} 🐾 #PetEmDia @petemdia_app'));
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'compartilhar'), erro: true);
    }
  }

  List<String> _checklist() {
    final pet = widget.pet;
    final remedios = _lembretes.where((l) => l.tipo == TipoLembrete.remedio).map((l) => l.titulo);
    final antirrabica = _vacinas.any((v) => v.nome.toLowerCase().contains('raiva') || v.nome.toLowerCase().contains('antirr'));
    return [
      '📄 Carteirinha em PDF (aba Carteirinha)',
      antirrabica ? '💉 Comprovante da antirrábica (hotel costuma exigir)' : '💉 Antirrábica em dia (hotel costuma exigir)',
      '🥣 Ração para os dias da viagem + 1 dia extra',
      for (final r in remedios) '💊 $r',
      '🥤 Pote de água e comida',
      if (pet.ehCachorro) '🦮 Guia, coleira com a plaquinha QR' else '🧺 Caixa de transporte',
      '🧸 Brinquedo ou paninho com cheiro de casa',
      '🧻 Saquinhos / tapete higiênico',
    ];
  }

  void _marcar(String item, bool v) {
    setState(() => v ? _marcados.add(item) : _marcados.remove(item));
    _prefs?.setStringList(_chave, _marcados.toList());
  }

  @override
  Widget build(BuildContext context) {
    final pet = widget.pet;
    final m = _memoria();
    final banho = banhoDaRaca(pet);
    final lista = _checklist();
    return Scaffold(
      appBar: AppBar(title: Text('📅 ${pet.nome}: memórias e rotina')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        RepaintBoundary(
          key: _card,
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(22)),
            child: Column(children: [
              Text(m.$1, style: const TextStyle(fontSize: 42)),
              Text(m.$2,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Cores.verde)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: pet.fotoUrl != null
                    ? Image.network(pet.fotoUrl!, height: 180, width: double.infinity, fit: BoxFit.cover)
                    : Container(
                        height: 140,
                        color: const Color(0xFFC9A46A),
                        alignment: Alignment.center,
                        child: Text(pet.ehCachorro ? '🐕' : '🐈', style: const TextStyle(fontSize: 70))),
              ),
              const SizedBox(height: 6),
              const Text('Pet em Dia 🐾 @petemdia_app', style: TextStyle(fontSize: 13, color: Colors.black45)),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        BotaoGrande('📸 Compartilhar', aoApertar: _compartilhar),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('🛁 Banho e tosa · ${pet.raca}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Cores.verde)),
            const SizedBox(height: 6),
            Text('Banho a cada ${banho.$1} dias${banho.$2 != null ? ' · tosa a cada ${banho.$2} dias' : ''}.',
                style: const TextStyle(fontSize: 17)),
            const Text('É uma referência — ajuste com o seu petshop.',
                style: TextStyle(fontSize: 14, color: Colors.black54)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                Notificacoes.abaPedida.value = 3;
                Navigator.popUntil(context, (r) => r.isFirst);
                avisar(context, 'Toque em + e escolha "Banho" com ${banho.$1} dias.');
              },
              child: const Text('Criar lembrete de banho'),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(
                  child: Text('🧳 Checklist de viagem',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Cores.verde))),
              TextButton(
                  onPressed: () {
                    setState(() => _marcados.clear());
                    _prefs?.remove(_chave);
                  },
                  child: const Text('Limpar')),
            ]),
            for (final i in lista)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _marcados.contains(i),
                onChanged: (v) => _marcar(i, v ?? false),
                title: Text(i,
                    style: TextStyle(
                        fontSize: 16,
                        decoration: _marcados.contains(i) ? TextDecoration.lineThrough : null,
                        color: _marcados.contains(i) ? Colors.black45 : Colors.black87)),
              ),
          ]),
        ),
        const SizedBox(height: 20),
      ]),
    );
  }
}
