import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Meus veterinários: cadastra uma vez e escolhe na hora de registrar
/// consulta, exame ou vacina.
class VeterinariosTela extends StatelessWidget {
  const VeterinariosTela({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('👩‍⚕️ Meus veterinários')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.veterinarios(),
        builder: (context, snap) {
          final vets = snap.data ?? const [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            const Text('Cadastre uma vez e escolha na hora de registrar uma consulta ou exame.',
                style: TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 12),
            if (vets.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 30),
                child: Vazio('🩺', 'Nenhum veterinário cadastrado ainda.'),
              ),
            for (final v in vets) _CartaoVet(v),
            const SizedBox(height: 8),
            BotaoGrande('➕ Adicionar veterinário', aoApertar: () => editarVeterinario(context)),
          ]);
        },
      ),
    );
  }
}

class _CartaoVet extends StatelessWidget {
  final Map<String, dynamic> v;
  const _CartaoVet(this.v);

  @override
  Widget build(BuildContext context) {
    final linha2 = [
      if ((v['crmv'] ?? '').toString().isNotEmpty) 'CRMV ${v['crmv']}',
      if ((v['clinica'] ?? '').toString().isNotEmpty) v['clinica'],
    ].join(' · ');
    final tel = (v['telefone'] ?? '').toString();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        leading: const CircleAvatar(
            radius: 24, backgroundColor: Color(0xFFFFF3E6), child: Text('👩‍⚕️', style: TextStyle(fontSize: 22))),
        title: Text('${v['nome']}${v['favorito'] == true ? ' ⭐' : ''}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Cores.verde)),
        subtitle: Text([linha2, if (tel.isNotEmpty) '📞 $tel'].where((e) => e.isNotEmpty).join('\n'),
            style: const TextStyle(fontSize: 14)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (tel.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.call, color: Cores.verdeOk),
              onPressed: () => launchUrl(Uri.parse('tel:${tel.replaceAll(RegExp(r'[^0-9+]'), '')}')),
            ),
          IconButton(icon: const Icon(Icons.edit), onPressed: () => editarVeterinario(context, v)),
        ]),
      ),
    );
  }
}

/// Formulário para adicionar ou editar um veterinário. Devolve o vet salvo.
Future<Map<String, dynamic>?> editarVeterinario(BuildContext context, [Map<String, dynamic>? atual]) {
  final nome = TextEditingController(text: atual?['nome'] ?? '');
  final crmv = TextEditingController(text: atual?['crmv'] ?? '');
  final clinica = TextEditingController(text: atual?['clinica'] ?? '');
  final tel = TextEditingController(text: atual?['telefone'] ?? '');
  var favorito = atual?['favorito'] == true;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(atual == null ? 'Novo veterinário' : 'Editar veterinário',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
            const SizedBox(height: 12),
            TextField(controller: nome, textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nome (ex: Dra. Ana Souza)')),
            const SizedBox(height: 10),
            TextField(controller: crmv, decoration: const InputDecoration(labelText: 'CRMV (opcional)')),
            const SizedBox(height: 10),
            TextField(controller: clinica, textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Clínica (opcional)')),
            const SizedBox(height: 10),
            TextField(controller: tel, keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Telefone (opcional)')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: favorito,
              onChanged: (b) => setS(() => favorito = b),
              title: const Text('⭐ Veterinário principal', style: TextStyle(fontSize: 17)),
            ),
            BotaoGrande('Salvar', aoApertar: () async {
              if (nome.text.trim().isEmpty) return avisar(ctx, 'Escreva o nome.', erro: true);
              final dados = {
                if (atual?['id'] != null) 'id': atual!['id'],
                'nome': nome.text.trim(),
                'crmv': crmv.text.trim().isEmpty ? null : crmv.text.trim(),
                'clinica': clinica.text.trim().isEmpty ? null : clinica.text.trim(),
                'telefone': tel.text.trim().isEmpty ? null : tel.text.trim(),
                'favorito': favorito,
              };
              try {
                await repo.salvarVeterinario(dados);
                if (ctx.mounted) Navigator.pop(ctx, dados);
              } catch (e) {
                if (ctx.mounted) avisar(ctx, motivoErro(e, 'salvar'), erro: true);
              }
            }),
            if (atual?['id'] != null)
              TextButton(
                onPressed: () async {
                  try {
                    await repo.apagarVeterinario(atual!['id']);
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    if (ctx.mounted) avisar(ctx, motivoErro(e, 'apagar'), erro: true);
                  }
                },
                child: const Text('Apagar', style: TextStyle(color: Cores.vermelho, fontSize: 16)),
              ),
          ]),
        ),
      ),
    ),
  );
}
