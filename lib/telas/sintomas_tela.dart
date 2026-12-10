import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/pet.dart';
import '../servicos/cuidados.dart';
import '../servicos/pdf_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// 🤒 Diário de saúde: anota o que o pet teve, com foto, para mostrar ao vet.
class SintomasTela extends StatefulWidget {
  final Pet pet;
  const SintomasTela({super.key, required this.pet});
  @override
  State<SintomasTela> createState() => _SintomasTelaState();
}

const _etiquetas = ['Vômito', 'Diarreia', 'Apetite', 'Tosse', 'Coceira', 'Mancando', 'Febre', 'Tristeza', 'Outro'];

class _SintomasTelaState extends State<SintomasTela> {
  List<Map<String, dynamic>>? _lista;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final l = await Cuidados.sintomas(widget.pet.id);
      if (mounted) setState(() => _lista = l);
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'carregar o diário'), erro: true);
    }
  }

  String _quando(String iso) {
    final d = DateTime.parse(iso).toLocal();
    final h = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final hoje = DateTime.now();
    if (d.year == hoje.year && d.month == hoje.month && d.day == hoje.day) return 'Hoje · $h';
    final ontem = hoje.subtract(const Duration(days: 1));
    if (d.year == ontem.year && d.month == ontem.month && d.day == ontem.day) return 'Ontem · $h';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} · $h';
  }

  Future<void> _novo() async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _NovoSintoma(pet: widget.pet),
    );
    if (ok == true) _carregar();
  }

  Future<void> _pdf() async {
    final l = (_lista ?? [])
        .where((s) => DateTime.parse('${s['criado_em']}').isAfter(DateTime.now().subtract(const Duration(days: 30))))
        .toList();
    try {
      await PdfServico.enviarSintomas(widget.pet, l);
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'gerar o PDF'), erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _lista;
    return Scaffold(
      appBar: AppBar(title: Text('🤒 Diário de saúde · ${widget.pet.nome}')),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              BotaoGrande('+ Anotar sintoma', aoApertar: _novo),
              const SizedBox(height: 10),
              BotaoGrande('📄 Mostrar 30 dias ao veterinário', cor: Cores.verde, contorno: true, aoApertar: _pdf),
              const SizedBox(height: 16),
              if (l.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('Nada anotado. Quando o pet tiver algo diferente, anote aqui — '
                      'acaba o "acho que ele está assim faz uns dias".',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
                ),
              for (final s in l)
                Dismissible(
                  key: ValueKey(s['id']),
                  direction: DismissDirection.endToStart,
                  background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: Cores.vermelho,
                      child: const Icon(Icons.delete, color: Colors.white)),
                  onDismissed: (_) => Cuidados.apagarSintoma(s['id'] as int),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_quando('${s['criado_em']}'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Cores.verde)),
                      if ('${s['texto'] ?? ''}'.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('${s['texto']}', style: const TextStyle(fontSize: 17)),
                        ),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        for (final e in List<String>.from(s['etiquetas'] ?? const []))
                          Container(
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                                color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(8)),
                            child: Text(e,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFB55400))),
                          ),
                      ]),
                      if ((s['fotos'] as List? ?? []).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Wrap(spacing: 8, children: [
                            for (final u in List<String>.from(s['fotos']))
                              GestureDetector(
                                onTap: () => showDialog(
                                    context: context,
                                    builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(u)))),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.network(u, width: 90, height: 70, fit: BoxFit.cover),
                                ),
                              ),
                          ]),
                        ),
                    ]),
                  ),
                ),
            ]),
    );
  }
}

class _NovoSintoma extends StatefulWidget {
  final Pet pet;
  const _NovoSintoma({required this.pet});
  @override
  State<_NovoSintoma> createState() => _NovoSintomaState();
}

class _NovoSintomaState extends State<_NovoSintoma> {
  final _texto = TextEditingController();
  final _sel = <String>{};
  final _fotos = <File>[];
  bool _salvando = false;

  Future<void> _foto(ImageSource origem) async {
    final x = await ImagePicker().pickImage(source: origem, maxWidth: 1080, imageQuality: 75);
    if (x != null && mounted) setState(() => _fotos.add(File(x.path)));
  }

  Future<void> _salvar() async {
    if (_texto.text.trim().isEmpty && _sel.isEmpty) {
      return avisar(context, 'Escreva o que aconteceu ou escolha uma etiqueta.', erro: true);
    }
    setState(() => _salvando = true);
    try {
      await Cuidados.anotarSintoma(widget.pet.id, _texto.text.trim(), _sel.toList(), _fotos);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _salvando = false);
        avisar(context, motivoErro(e, 'salvar'), erro: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('O que o ${widget.pet.nome} teve?',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in _etiquetas)
              FilterChip(
                label: Text(e, style: const TextStyle(fontSize: 15)),
                selected: _sel.contains(e),
                onSelected: (v) => setState(() => v ? _sel.add(e) : _sel.remove(e)),
              ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _texto,
            maxLines: 3,
            style: const TextStyle(fontSize: 17),
            decoration: const InputDecoration(hintText: 'Ex: vomitou 2x de manhã, cocô mole'),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, children: [
            for (final f in _fotos)
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.file(f, width: 80, height: 64, fit: BoxFit.cover)),
          ]),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: () => _foto(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Tirar foto')),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: () => _foto(ImageSource.gallery),
                  icon: const Icon(Icons.photo),
                  label: const Text('Da galeria')),
            ),
          ]),
          const SizedBox(height: 12),
          BotaoGrande('Salvar', carregando: _salvando, aoApertar: _salvando ? null : _salvar),
        ]),
      ),
    );
  }
}
