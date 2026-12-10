import 'package:flutter/material.dart';

import '../logica/racas.dart';
import '../models/pet.dart';
import '../servicos/cuidados.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Faixa de peso comum de um ADULTO da raça (referência, não diagnóstico).
(double, double)? faixaDaRaca(Pet pet) {
  if (!pet.ehCachorro) return const (3, 6);
  final r = pet.raca.toLowerCase();
  const tabela = <String, (double, double)>{
    'golden': (25, 34), 'labrador': (25, 36), 'shih': (4, 7.5), 'york': (2, 3.5),
    'spitz': (1.5, 3.5), 'lulu': (1.5, 3.5), 'pinscher': (2, 4.5), 'bulldog francês': (8, 14),
    'buldogue francês': (8, 14), 'border': (12, 20), 'pastor alemão': (22, 40), 'rottweiler': (35, 60),
    'beagle': (9, 11), 'dachshund': (7, 15), 'salsicha': (7, 15), 'maltês': (2, 4), 'pug': (6, 9),
    'lhasa': (5, 8), 'husky': (16, 27), 'poodle toy': (2, 4), 'poodle': (4, 8), 'chihuahua': (1.5, 3),
    'boxer': (25, 32), 'pit': (14, 27), 'schnauzer': (5, 8), 'cocker': (12, 15),
  };
  for (final e in tabela.entries) {
    if (r.contains(e.key)) return e.value;
  }
  return null;
}

class PesoTela extends StatefulWidget {
  final Pet pet;
  const PesoTela({super.key, required this.pet});
  @override
  State<PesoTela> createState() => _PesoTelaState();
}

class _PesoTelaState extends State<PesoTela> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = await Cuidados.pesos(widget.pet.id);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'carregar o peso'), erro: true);
    }
  }

  Future<void> _novo() async {
    final ctl = TextEditingController();
    final kg = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Peso de hoje do ${widget.pet.nome}'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 24),
          decoration: const InputDecoration(suffixText: 'kg', hintText: '30,5'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, double.tryParse(ctl.text.replaceAll(',', '.'))),
              child: const Text('Salvar')),
        ],
      ),
    );
    if (kg == null || kg <= 0 || kg >= 200) return;
    try {
      await Cuidados.registrarPeso(widget.pet.id, kg);
      await _carregar();
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'salvar o peso'), erro: true);
    }
  }

  String _kg(num v) => '${v.toStringAsFixed(1).replaceAll('.', ',')} kg';

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    final faixa = widget.pet.idadeMeses >= 12 ? faixaDaRaca(widget.pet) : null;
    final atual = (l != null && l.isNotEmpty) ? (l.last['kg'] as num).toDouble() : widget.pet.pesoKg;
    String? variacao;
    if (l != null && l.length >= 2) {
      final dif = atual - (l.first['kg'] as num).toDouble();
      if (dif.abs() >= 0.1) variacao = '${dif > 0 ? '▲' : '▼'} ${_kg(dif.abs())} desde o 1º registro';
    }
    String? alerta;
    if (faixa != null && atual > 0) {
      if (atual > faixa.$2) alerta = '⚠️ Acima da faixa comum da raça (${_kg(faixa.$1)} a ${_kg(faixa.$2)}). Vale conversar com o veterinário.';
      if (atual < faixa.$1) alerta = '⚠️ Abaixo da faixa comum da raça (${_kg(faixa.$1)} a ${_kg(faixa.$2)}). Vale conversar com o veterinário.';
    }
    return Scaffold(
      appBar: AppBar(title: Text('⚖️ Peso do ${widget.pet.nome}')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _novo, backgroundColor: Cores.laranja, label: const Text('Registrar peso'), icon: const Icon(Icons.add)),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_kg(atual), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Cores.verde)),
                  if (variacao != null) Text(variacao, style: const TextStyle(fontSize: 15, color: Colors.black54)),
                  const SizedBox(height: 12),
                  if (l.length >= 2)
                    SizedBox(height: 180, child: CustomPaint(painter: _Grafico(l, faixa), size: Size.infinite))
                  else
                    const Text('Registre o peso algumas vezes (ex: 1 vez por semana) para ver o gráfico.',
                        style: TextStyle(fontSize: 16, color: Colors.black54)),
                  if (faixa != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('Faixa verde: peso comum de um adulto da raça (${_kg(faixa.$1)} a ${_kg(faixa.$2)})',
                          style: const TextStyle(fontSize: 13, color: Cores.verdeOk)),
                    ),
                ]),
              ),
              if (alerta != null)
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(16)),
                  child: Text(alerta, style: const TextStyle(fontSize: 16)),
                ),
              for (final a in avisosDaRaca(widget.pet.raca, widget.pet.pesoKg, widget.pet.ehCachorro))
                Container(
                  margin: const EdgeInsets.only(top: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(14)),
                  child: Text('💡 $a', style: const TextStyle(fontSize: 15, color: Color(0xFF6B5200))),
                ),
              const SizedBox(height: 14),
              for (final p in l.reversed)
                Dismissible(
                  key: ValueKey(p['id']),
                  direction: DismissDirection.endToStart,
                  background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: Cores.vermelho,
                      child: const Icon(Icons.delete, color: Colors.white)),
                  onDismissed: (_) => Cuidados.apagarPeso(p['id'] as int).then((_) => _carregar()),
                  child: ListTile(
                    title: Text(_kg(p['kg'] as num), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    trailing: Text('${p['data']}'.split('-').reversed.join('/'),
                        style: const TextStyle(fontSize: 16, color: Colors.black54)),
                  ),
                ),
            ]),
    );
  }
}

class _Grafico extends CustomPainter {
  final List<Map<String, dynamic>> pontos;
  final (double, double)? faixa;
  _Grafico(this.pontos, this.faixa);

  @override
  void paint(Canvas canvas, Size s) {
    final vals = pontos.map((p) => (p['kg'] as num).toDouble()).toList();
    var minV = vals.reduce((a, b) => a < b ? a : b), maxV = vals.reduce((a, b) => a > b ? a : b);
    if (faixa != null) {
      minV = minV < faixa!.$1 ? minV : faixa!.$1;
      maxV = maxV > faixa!.$2 ? maxV : faixa!.$2;
    }
    final pad = (maxV - minV) * 0.15 + 0.5;
    minV -= pad;
    maxV += pad;
    double y(double v) => s.height - (v - minV) / (maxV - minV) * s.height;
    if (faixa != null) {
      canvas.drawRect(Rect.fromLTRB(0, y(faixa!.$2), s.width, y(faixa!.$1)),
          Paint()..color = const Color(0xFFE8F5E9));
    }
    final linha = Paint()
      ..color = Cores.laranja
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    final caminho = Path();
    for (var i = 0; i < vals.length; i++) {
      final o = Offset(vals.length == 1 ? s.width / 2 : i * s.width / (vals.length - 1), y(vals[i]));
      i == 0 ? caminho.moveTo(o.dx, o.dy) : caminho.lineTo(o.dx, o.dy);
      canvas.drawCircle(o, 4.5, Paint()..color = Cores.laranja);
    }
    canvas.drawPath(caminho, linha);
  }

  @override
  bool shouldRepaint(covariant _Grafico old) => old.pontos != pontos;
}
