import 'package:flutter/material.dart';

import '../models/pet.dart';
import '../servicos/cuidados.dart';
import '../servicos/notificacoes.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// 📦 Estoque de tudo (ração, tapete, petisco...) e quanto o pet custa por mês.
class EstoqueTela extends StatefulWidget {
  final Pet pet;
  const EstoqueTela({super.key, required this.pet});
  @override
  State<EstoqueTela> createState() => _EstoqueTelaState();
}

const _modelos = [
  ('🥣', 'Ração', 30), ('🧻', 'Tapete higiênico', 15), ('🦴', 'Petisco', 20), ('🪣', 'Areia', 20),
  ('🧴', 'Shampoo', 60), ('💊', 'Remédio', 30), ('🛁', 'Banho e tosa', 30), ('🐛', 'Vermífugo', 90),
];

class _EstoqueTelaState extends State<EstoqueTela> {
  List<Map<String, dynamic>>? _itens;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = await Cuidados.estoque(widget.pet.id);
      if (mounted) setState(() => _itens = l);
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'carregar o estoque'), erro: true);
    }
  }

  int _restam(Map it) {
    final comprado = DateTime.parse('${it['comprado_em']}');
    final hoje = DateTime.now();
    final fim = comprado.add(Duration(days: (it['dura_dias'] as num).toInt()));
    return fim.difference(DateTime(hoje.year, hoje.month, hoje.day)).inDays;
  }

  String _reais(num v) => 'R\$ ${v.toStringAsFixed(2).replaceAll('.', ',')}';

  Future<void> _editar([Map<String, dynamic>? it]) async {
    final item = TextEditingController(text: it?['item'] ?? '');
    final dias = TextEditingController(text: it == null ? '' : '${it['dura_dias']}');
    final preco = TextEditingController(
        text: it?['preco'] == null ? '' : (it!['preco'] as num).toStringAsFixed(2).replaceAll('.', ','));
    var emoji = it?['emoji'] ?? '📦';
    final salvar = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(it == null ? 'Novo item' : 'Editar item',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
            if (it == null) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final m in _modelos)
                  ActionChip(
                    label: Text('${m.$1} ${m.$2}', style: const TextStyle(fontSize: 15)),
                    onPressed: () => set(() {
                      emoji = m.$1;
                      item.text = m.$2;
                      if (dias.text.isEmpty) dias.text = '${m.$3}';
                    }),
                  ),
              ]),
            ],
            const SizedBox(height: 10),
            TextField(controller: item, style: const TextStyle(fontSize: 17), decoration: const InputDecoration(labelText: 'O que é (ex: Ração Golden 15 kg)')),
            const SizedBox(height: 8),
            TextField(
                controller: dias,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 17),
                decoration: const InputDecoration(labelText: 'Dura quantos dias?', suffixText: 'dias')),
            const SizedBox(height: 8),
            TextField(
                controller: preco,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 17),
                decoration: const InputDecoration(labelText: 'Quanto custou? (opcional)', prefixText: 'R\$ ')),
            const SizedBox(height: 12),
            BotaoGrande('Salvar', aoApertar: () => Navigator.pop(ctx, true)),
            if (it != null)
              TextButton(
                onPressed: () async {
                  await Cuidados.apagarItem(it['id'] as int);
                  if (ctx.mounted) Navigator.pop(ctx, false);
                  _carregar();
                },
                child: const Text('Apagar item', style: TextStyle(color: Cores.vermelho, fontSize: 16)),
              ),
          ]),
        ),
      ),
    );
    if (salvar != true) return;
    final d = int.tryParse(dias.text.trim());
    if (item.text.trim().isEmpty || d == null || d < 1 || d > 365) {
      if (mounted) avisar(context, 'Preencha o item e quantos dias dura (1 a 365).', erro: true);
      return;
    }
    try {
      await Cuidados.salvarItem(widget.pet.id, {
        'id': it?['id'],
        'item': item.text.trim(),
        'emoji': emoji,
        'dura_dias': d,
        'preco': double.tryParse(preco.text.replaceAll('.', '').replaceAll(',', '.')),
        if (it == null) 'comprado_em': DateTime.now().toIso8601String().substring(0, 10),
      });
      _carregar();
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'salvar'), erro: true);
    }
  }

  Future<void> _compreiDeNovo(Map<String, dynamic> it) async {
    try {
      await Cuidados.salvarItem(widget.pet.id, {
        'id': it['id'],
        'item': it['item'],
        'emoji': it['emoji'],
        'dura_dias': it['dura_dias'],
        'preco': it['preco'],
        'comprado_em': DateTime.now().toIso8601String().substring(0, 10),
      });
      _carregar();
      if (mounted) avisar(context, '${it['item']}: contagem recomeçou hoje ✅');
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'salvar'), erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _itens;
    final custo = (l ?? []).where((i) => i['preco'] != null).fold<double>(
        0, (s, i) => s + (i['preco'] as num).toDouble() * 30 / (i['dura_dias'] as num).toDouble());
    return Scaffold(
      appBar: AppBar(title: const Text('📦 Estoque e gastos')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _editar(), backgroundColor: Cores.laranja, icon: const Icon(Icons.add), label: const Text('Item')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Cadastre o que você compra para o pet (ração, tapete, petisco…). '
                      'O app avisa quando está acabando e soma quanto ele custa por mês.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
                ),
              for (final it in l) _cartao(it),
              if (custo > 0)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('💰 O ${widget.pet.nome} custa ${_reais(custo)}/mês',
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Cores.verde)),
                    const SizedBox(height: 6),
                    for (final i in l.where((i) => i['preco'] != null))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          Expanded(child: Text('${i['emoji']} ${i['item']}', style: const TextStyle(fontSize: 16))),
                          Text(_reais((i['preco'] as num) * 30 / (i['dura_dias'] as num)),
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    Text('Por ano: ${_reais(custo * 12)}', style: const TextStyle(fontSize: 15, color: Colors.black54)),
                  ]),
                ),
            ]),
    );
  }

  Widget _cartao(Map<String, dynamic> it) {
    final r = _restam(it);
    final total = (it['dura_dias'] as num).toInt();
    final pouco = r <= 5;
    final cor = r <= 0 ? Cores.vermelho : (pouco ? const Color(0xFFFF9800) : Cores.verdeOk);
    return GestureDetector(
      onTap: () => _editar(it),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text('${it['emoji']} ${it['item']}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
            Text(r <= 0 ? 'Acabou' : (r == 1 ? '1 dia' : '$r dias'),
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: cor)),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
                value: (r / total).clamp(0, 1).toDouble(),
                minHeight: 10,
                color: cor,
                backgroundColor: const Color(0xFFEEEEEE)),
          ),
          if (pouco) ...[
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: Cores.laranja),
                  onPressed: () {
                    Notificacoes.abaPedida.value = 4;
                    Navigator.popUntil(context, (r) => r.isFirst);
                  },
                  child: const Text('🛒 Ver nos parceiros'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(onPressed: () => _compreiDeNovo(it), child: const Text('✅ Comprei')),
              ),
            ]),
          ],
        ]),
      ),
    );
  }
}
