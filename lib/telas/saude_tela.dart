import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/datas.dart';
import '../models/pet.dart';
import '../servicos/estado_app.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'lembretes_tela.dart';
import 'plus_tela.dart';
import 'veterinarios_tela.dart';

const _tipos = {
  'consulta': ('🩺', 'Consulta'),
  'exame': ('🧪', 'Exame'),
  'receita': ('💊', 'Receita'),
  'documento': ('📄', 'Documento'),
};
final _fmt = DateFormat('dd/MM/yyyy');

/// Saúde do pet (Plus): consultas, exames, receitas e documentos com fotos.
/// A família vê tudo.
class SaudeTela extends StatefulWidget {
  final Pet pet;
  const SaudeTela({super.key, required this.pet});
  @override
  State<SaudeTela> createState() => _SaudeTelaState();
}

class _SaudeTelaState extends State<SaudeTela> {
  String? _filtro;
  Pet get pet => widget.pet;

  void _novo([Map<String, dynamic>? r]) {
    if (!estado.plus) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => RegistroSaudeTela(pet: pet, atual: r)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('🩺 Saúde ${pet.doNome}')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Cores.laranja,
        foregroundColor: Cores.branco,
        onPressed: _novo,
        icon: const Icon(Icons.add),
        label: const Text('Registrar', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.registrosSaude(pet.id),
        builder: (context, snap) {
          final todos = snap.data ?? const [];
          final lista = _filtro == null ? todos : todos.where((r) => r['tipo'] == _filtro).toList();
          return ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 100), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              _chip(null, 'Tudo'),
              for (final e in _tipos.entries) _chip(e.key, '${e.value.$1} ${e.value.$2}s'),
            ]),
            const SizedBox(height: 12),
            if (!estado.plus)
              Container(
                padding: const EdgeInsets.all(14),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(16)),
                child: const Text(
                    '⭐ Guardar consultas, exames, receitas e documentos é do Plus. Tudo fica junto, com fotos, e a família vê também.',
                    style: TextStyle(fontSize: 15)),
              ),
            if (lista.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Vazio('🩺',
                    'Nada registrado ainda.\nToque em "Registrar" depois da próxima consulta ou exame ${pet.doNome}.'),
              ),
            for (final r in lista) _cartao(r),
          ]);
        },
      ),
    );
  }

  Widget _chip(String? tipo, String texto) {
    final on = _filtro == tipo;
    return ChoiceChip(
      label: Text(texto, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
          color: on ? const Color(0xFFB55400) : Colors.black87)),
      selected: on,
      selectedColor: const Color(0xFFFFF3E6),
      onSelected: (_) => setState(() => _filtro = tipo),
    );
  }

  Widget _cartao(Map<String, dynamic> r) {
    final t = _tipos[r['tipo']] ?? ('📄', '');
    final arqs = List<String>.from(r['arquivos'] ?? const []);
    final data = lerData(r['data']);
    final vet = [if ((r['vet_nome'] ?? '').toString().isNotEmpty) r['vet_nome'],
      if ((r['vet_crmv'] ?? '').toString().isNotEmpty) 'CRMV ${r['vet_crmv']}'].join(' · ');
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _novo(r),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 48, height: 48, alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(14)),
              child: Text(t.$1, style: const TextStyle(fontSize: 26)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['titulo']}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cores.verde)),
                Text([if (data != null) _fmt.format(data), if (vet.isNotEmpty) vet,
                  if (arqs.isNotEmpty) '${arqs.length} foto${arqs.length > 1 ? 's' : ''}'].join(' · '),
                    style: const TextStyle(fontSize: 14, color: Colors.black54)),
                if ((r['notas'] ?? '').toString().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('"${r['notas']}"', maxLines: 3, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14.5)),
                  ),
                if (r['tipo'] == 'receita')
                  TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: Cores.laranja),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => LembretesTela(pet: pet))),
                    icon: const Icon(Icons.alarm_add, size: 20),
                    label: const Text('Criar lembrete do remédio',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Registrar ou editar uma consulta, exame, receita ou documento.
class RegistroSaudeTela extends StatefulWidget {
  final Pet pet;
  final Map<String, dynamic>? atual;
  const RegistroSaudeTela({super.key, required this.pet, this.atual});
  @override
  State<RegistroSaudeTela> createState() => _RegistroSaudeTelaState();
}

class _RegistroSaudeTelaState extends State<RegistroSaudeTela> {
  late String _tipo = widget.atual?['tipo'] ?? 'consulta';
  late final _titulo = TextEditingController(text: widget.atual?['titulo'] ?? '');
  late final _notas = TextEditingController(text: widget.atual?['notas'] ?? '');
  late DateTime _data = lerData(widget.atual?['data']) ?? DateTime.now();
  late String? _vetNome = widget.atual?['vet_nome'];
  late String? _vetCrmv = widget.atual?['vet_crmv'];
  late final List<String> _arquivos = List<String>.from(widget.atual?['arquivos'] ?? const []);
  final List<File> _novos = [];
  bool _salvando = false;

  bool get editando => widget.atual?['id'] != null;

  Future<void> _foto(ImageSource src) async {
    final x = await ImagePicker().pickImage(source: src, imageQuality: 75, maxWidth: 1800);
    if (x != null) setState(() => _novos.add(File(x.path)));
  }

  Future<void> _escolherVet() async {
    final escolhido = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.veterinarios(),
        builder: (ctx, snap) {
          final vets = snap.data ?? const [];
          return ListView(shrinkWrap: true, padding: const EdgeInsets.all(12), children: [
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Qual veterinário?',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Cores.verde)),
            ),
            for (final v in vets)
              ListTile(
                leading: const Text('👩‍⚕️', style: TextStyle(fontSize: 24)),
                title: Text('${v['nome']}${v['favorito'] == true ? ' ⭐' : ''}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                subtitle: Text([if (v['crmv'] != null) 'CRMV ${v['crmv']}', if (v['clinica'] != null) v['clinica']]
                    .join(' · ')),
                onTap: () => Navigator.pop(ctx, v),
              ),
            ListTile(
              leading: const Icon(Icons.add, color: Cores.laranja),
              title: const Text('Cadastrar novo veterinário',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Cores.laranja)),
              onTap: () async {
                final novo = await editarVeterinario(ctx);
                if (ctx.mounted && novo != null) Navigator.pop(ctx, novo);
              },
            ),
            if (_vetNome != null)
              ListTile(
                leading: const Icon(Icons.close),
                title: const Text('Sem veterinário'),
                onTap: () => Navigator.pop(ctx, <String, dynamic>{}),
              ),
          ]);
        },
      ),
    );
    if (escolhido == null) return;
    setState(() {
      _vetNome = escolhido['nome'];
      _vetCrmv = escolhido['crmv'];
    });
  }

  Future<void> _salvar() async {
    if (_titulo.text.trim().isEmpty) {
      return avisar(context, 'Escreva um título. Ex: Consulta de rotina, Hemograma…', erro: true);
    }
    setState(() => _salvando = true);
    try {
      final urls = [..._arquivos];
      for (final f in _novos) {
        urls.add(await repo.subirArquivoSaude(widget.pet.id, f));
      }
      await repo.salvarRegistroSaude({
        if (editando) 'id': widget.atual!['id'],
        'pet_id': widget.pet.id,
        'tipo': _tipo,
        'titulo': _titulo.text.trim(),
        'data': gravarData(_data),
        'vet_nome': _vetNome,
        'vet_crmv': _vetCrmv,
        'notas': _notas.text.trim().isEmpty ? null : _notas.text.trim(),
        'arquivos': urls,
      });
      if (mounted) {
        avisar(context, 'Salvo! ✅');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'salvar'), erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _apagar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar este registro?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apagar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.apagarRegistroSaude(widget.atual!['id']);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'apagar'), erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(editando ? 'Editar registro' : 'Novo registro')),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const Text('O que é?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.black54)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final e in _tipos.entries)
            ChoiceChip(
              label: Text('${e.value.$1} ${e.value.$2}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
                      color: _tipo == e.key ? const Color(0xFFB55400) : Colors.black87)),
              selected: _tipo == e.key,
              selectedColor: const Color(0xFFFFF3E6),
              onSelected: (_) => setState(() => _tipo = e.key),
            ),
        ]),
        const SizedBox(height: 14),
        TextField(
          controller: _titulo,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 18),
          decoration: InputDecoration(labelText: switch (_tipo) {
            'exame' => 'Qual exame? (ex: Hemograma)',
            'receita' => 'Remédio (ex: Antibiótico por 7 dias)',
            'documento' => 'Documento (ex: Atestado de viagem)',
            _ => 'Título (ex: Consulta de rotina)',
          }),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: () async {
            final d = await showDatePicker(
              context: context,
              initialDate: _data,
              firstDate: DateTime(DateTime.now().year - 30),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (d != null) setState(() => _data = d);
          },
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Data'),
            child: Text('📅 ${_fmt.format(_data)}', style: const TextStyle(fontSize: 18)),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _escolherVet,
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Veterinário (opcional)'),
            child: Row(children: [
              const Text('👩‍⚕️ ', style: TextStyle(fontSize: 18)),
              Expanded(
                child: Text(
                    _vetNome == null ? 'Escolher' : '$_vetNome${_vetCrmv != null ? ' · CRMV $_vetCrmv' : ''}',
                    style: TextStyle(fontSize: 17, color: _vetNome == null ? Cores.laranja : Colors.black87,
                        fontWeight: FontWeight.w700)),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notas,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          style: const TextStyle(fontSize: 17),
          decoration: const InputDecoration(labelText: 'O que o vet falou / observações'),
        ),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final u in _arquivos)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12),
                  child: Image.network(u, width: 90, height: 90, fit: BoxFit.cover)),
              Positioned(right: 0, top: 0, child: _xis(() => setState(() => _arquivos.remove(u)))),
            ]),
          for (final f in _novos)
            Stack(children: [
              ClipRRect(borderRadius: BorderRadius.circular(12),
                  child: Image.file(f, width: 90, height: 90, fit: BoxFit.cover)),
              Positioned(right: 0, top: 0, child: _xis(() => setState(() => _novos.remove(f)))),
            ]),
        ]),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: BotaoGrande('📷 Foto', cor: Cores.verde, contorno: true, altura: 54,
              aoApertar: () => _foto(ImageSource.camera))),
          const SizedBox(width: 10),
          Expanded(child: BotaoGrande('🖼️ Galeria', cor: Cores.verde, contorno: true, altura: 54,
              aoApertar: () => _foto(ImageSource.gallery))),
        ]),
        const SizedBox(height: 18),
        BotaoGrande('Salvar', carregando: _salvando, aoApertar: _salvando ? null : _salvar),
        if (editando)
          TextButton(onPressed: _apagar,
              child: const Text('Apagar registro', style: TextStyle(color: Cores.vermelho, fontSize: 16))),
        const SizedBox(height: 20),
      ]),
    );
  }

  Widget _xis(VoidCallback f) => GestureDetector(
        onTap: f,
        child: const CircleAvatar(radius: 13, backgroundColor: Colors.black54,
            child: Icon(Icons.close, size: 16, color: Colors.white)),
      );
}
