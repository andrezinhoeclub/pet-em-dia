import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../logica/calendario_vacinas.dart';
import '../logica/racas.dart';
import '../models/pet.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'plus_tela.dart';

/// TELA 3 — Adicionar Pet. Ao salvar, já monta o calendário de vacinas.
class AdicionarPetTela extends StatefulWidget {
  final bool primeiro;
  const AdicionarPetTela({super.key, this.primeiro = false});
  @override
  State<AdicionarPetTela> createState() => _AdicionarPetTelaState();
}

class _AdicionarPetTelaState extends State<AdicionarPetTela> {
  final _nome = TextEditingController();
  final _peso = TextEditingController();
  Especie _especie = Especie.cachorro;
  String _raca = 'SRD (vira-lata)';
  DateTime? _nascimento;
  String _sexo = 'macho';
  bool _castrado = false;
  File? _foto;
  bool _salvando = false;

  Future<void> _escolherFoto() async {
    final origem = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
              leading: const Icon(Icons.photo_camera, size: 30),
              title: const Text('Tirar foto agora', style: TextStyle(fontSize: 19)),
              onTap: () => Navigator.pop(ctx, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library, size: 30),
              title: const Text('Escolher da galeria', style: TextStyle(fontSize: 19)),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery)),
        ]),
      ),
    );
    if (origem == null) return;
    final x = await ImagePicker()
        .pickImage(source: origem, maxWidth: 1080, imageQuality: 80);
    if (x != null) setState(() => _foto = File(x.path));
  }

  Future<void> _escolherData() async {
    final hoje = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _nascimento ?? hoje.subtract(const Duration(days: 365)),
      firstDate: DateTime(hoje.year - 30),
      lastDate: hoje,
      helpText: 'Quando o pet nasceu?',
      initialEntryMode: DatePickerEntryMode.input, // digitar é mais fácil
    );
    if (d != null) setState(() => _nascimento = d);
  }

  Future<void> _salvar() async {
    final peso = double.tryParse(_peso.text.replaceAll(',', '.'));
    if (_nome.text.trim().isEmpty) return avisar(context, 'Escreva o nome do pet.', erro: true);
    if (_nascimento == null) {
      return avisar(context, 'Informe a data de nascimento (pode ser aproximada).', erro: true);
    }
    if (peso == null || peso <= 0 || peso > 120) {
      return avisar(context, 'Escreva o peso em kg. Ex: 12 ou 4,5', erro: true);
    }
    setState(() => _salvando = true);
    try {
      final id = await repo.criarPet(
        nome: _nome.text,
        especie: _especie,
        raca: _raca,
        nascimento: _nascimento!,
        pesoKg: peso,
        sexo: _sexo,
        castrado: _castrado,
        nomeTutor: estado.nomeUsuario,
        foto: _foto,
      );
      estado.escolherPet(id);
      Notificacoes.sincronizar();
      if (!mounted) return;
      final avisos = avisosDaRaca(_raca, peso, _especie == Especie.cachorro);
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${_nome.text.trim()} ${_sexo == 'femea' ? 'salva' : 'salvo'}! 🎉'),
          content: Text([
            'Já montamos o calendário de vacinas na Carteirinha.',
            ...avisos,
            avisoVeterinario,
          ].join('\n\n'), style: const TextStyle(fontSize: 17)),
          actions: [
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendi')),
          ],
        ),
      );
      if (mounted && !widget.primeiro) Navigator.pop(context);
    } on LimitePlano catch (e) {
      if (!mounted) return;
      avisar(context, e.mensagem, erro: true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
    } catch (e) {
      if (mounted) avisar(context, 'Não deu para salvar. Tente de novo.', erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final racas = _especie == Especie.cachorro ? racasCachorro : racasGato;
    if (!racas.contains(_raca)) _raca = racas.first;
    final fmt = DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.primeiro ? 'Vamos cadastrar seu pet' : 'Adicionar Pet'),
        automaticallyImplyLeading: !widget.primeiro,
      ),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        Center(
          child: GestureDetector(
            onTap: _escolherFoto,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Cores.branco,
                border: Border.all(color: Cores.laranja, width: 3),
                image: _foto == null
                    ? null
                    : DecorationImage(image: FileImage(_foto!), fit: BoxFit.cover),
              ),
              child: _foto == null
                  ? const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.photo_camera, color: Cores.laranja, size: 38),
                      Text('Foto', style: TextStyle(color: Cores.laranja, fontWeight: FontWeight.w800)),
                    ])
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 18),
        _rotulo('Nome'),
        TextField(controller: _nome, style: const TextStyle(fontSize: 20),
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Ex: Thor')),
        _rotulo('Espécie'),
        _escolha<Especie>(
          {Especie.cachorro: '🐕 Cachorro', Especie.gato: '🐈 Gato'},
          _especie,
          (v) => setState(() => _especie = v),
        ),
        _rotulo('Raça'),
        DropdownButtonFormField<String>(
          value: _raca,
          isExpanded: true,
          style: const TextStyle(fontSize: 19, color: Colors.black),
          items: [for (final r in racas) DropdownMenuItem(value: r, child: Text(r))],
          onChanged: (v) => setState(() => _raca = v!),
        ),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _rotulo('Nascimento'),
              InkWell(
                onTap: _escolherData,
                child: InputDecorator(
                  decoration: const InputDecoration(),
                  child: Text(_nascimento == null ? 'Tocar aqui' : fmt.format(_nascimento!),
                      style: const TextStyle(fontSize: 19)),
                ),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _rotulo('Peso (kg)'),
              TextField(
                controller: _peso,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(hintText: 'Ex: 12'),
              ),
            ]),
          ),
        ]),
        _rotulo('Sexo'),
        _escolha<String>({'macho': 'Macho', 'femea': 'Fêmea'}, _sexo,
            (v) => setState(() => _sexo = v)),
        _rotulo('Castrado?'),
        _escolha<bool>({true: 'Sim', false: 'Não'}, _castrado,
            (v) => setState(() => _castrado = v)),
        const SizedBox(height: 26),
        BotaoGrande('Salvar Pet', cor: Cores.verde, altura: 72,
            carregando: _salvando, aoApertar: _salvar),
        const SizedBox(height: 20),
      ]),
    );
  }

  Widget _rotulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(t, style: const TextStyle(fontSize: 16, color: Colors.black54, fontWeight: FontWeight.w700)),
      );

  Widget _escolha<T>(Map<T, String> opcoes, T atual, void Function(T) mudar) => Row(
        children: [
          for (final e in opcoes.entries) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => mudar(e.key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: 58,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: e.key == atual ? const Color(0xFFFFF3E6) : Cores.branco,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: e.key == atual ? Cores.laranja : const Color(0xFFDDDDDD),
                        width: 2),
                  ),
                  child: Text(e.value,
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: e.key == atual ? const Color(0xFFB55400) : Colors.black87)),
                ),
              ),
            ),
            if (e.key != opcoes.keys.last) const SizedBox(width: 10),
          ],
        ],
      );
}
