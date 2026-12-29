import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../logica/racas.dart';
import '../models/datas.dart';
import '../models/pet.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'plus_tela.dart';

/// Editar pet.
/// - Grátis: só troca a foto.
/// - Plus: edita tudo, guarda (faleceu / doado) ou exclui de vez.
class EditarPetTela extends StatefulWidget {
  final Pet pet;
  const EditarPetTela({super.key, required this.pet});
  @override
  State<EditarPetTela> createState() => _EditarPetTelaState();
}

class _EditarPetTelaState extends State<EditarPetTela> {
  late final _nome = TextEditingController(text: widget.pet.nome);
  late final _peso = TextEditingController(
      text: widget.pet.pesoKg.toStringAsFixed(widget.pet.pesoKg % 1 == 0 ? 0 : 1).replaceAll('.', ','));
  late String _raca = widget.pet.raca;
  late DateTime _nascimento = widget.pet.nascimento;
  late String _sexo = widget.pet.sexo;
  late bool _castrado = widget.pet.castrado;
  late bool _aprox = widget.pet.idadeAproximada;
  late final _anos = TextEditingController(text: '${widget.pet.idadeMeses ~/ 12}');
  late final _meses = TextEditingController(text: '${widget.pet.idadeMeses % 12}');
  late String? _porte = widget.pet.porte;
  late String _chip = widget.pet.microchip ?? 'nao_sei';
  late final _chipNum = TextEditingController(text: widget.pet.microchipNum ?? '');
  late String _saude = widget.pet.saude;
  File? _fotoNova;
  bool _salvando = false;

  Pet get pet => widget.pet;
  bool get plus => estado.plus;

  Future<void> _trocarFoto() async {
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
    final x = await ImagePicker().pickImage(source: origem, maxWidth: 1080, imageQuality: 80);
    if (x == null) return;
    setState(() {
      _fotoNova = File(x.path);
      _salvando = true;
    });
    try {
      await repo.trocarFoto(pet.id, _fotoNova!);
      if (mounted) avisar(context, 'Foto trocada! 📸');
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'trocar a foto'), erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _salvar() async {
    final peso = double.tryParse(_peso.text.replaceAll(',', '.'));
    if (_nome.text.trim().isEmpty) return avisar(context, 'Escreva o nome do pet.', erro: true);
    if (peso == null || peso <= 0 || peso > 120) {
      return avisar(context, 'Escreva o peso em kg. Ex: 12 ou 4,5', erro: true);
    }
    var nasc = _nascimento;
    if (_aprox) {
      final a = int.tryParse(_anos.text.trim()) ?? 0, m = int.tryParse(_meses.text.trim()) ?? 0;
      if (a == 0 && m == 0) return avisar(context, 'Escreva a idade aproximada (anos e/ou meses).', erro: true);
      final h = DateTime.now();
      nasc = DateTime(h.year, h.month - (a * 12 + m), 15);
    }
    setState(() => _salvando = true);
    try {
      await repo.atualizarPet(pet.id, {
        'nome': _nome.text.trim(),
        'raca': _raca,
        'nascimento': gravarData(nasc),
        'peso_kg': peso,
        'sexo': _sexo,
        'castrado': _castrado,
        'idade_aproximada': _aprox,
        'porte': _porte,
        'microchip': _chip,
        'microchip_num': _chip == 'tem' && _chipNum.text.trim().isNotEmpty ? _chipNum.text.trim() : null,
        'saude': _saude,
      });
      Notificacoes.sincronizar();
      if (mounted) {
        avisar(context, 'Dados salvos! ✅');
        Navigator.pop(context);
      }
    } on LimitePlano catch (e) {
      if (mounted) avisar(context, e.mensagem, erro: true);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para salvar. Confira a internet.', erro: true);
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  /// Guardar: faleceu ou foi doado. Histórico fica, avisos param.
  Future<void> _guardar(String status) async {
    final texto = status == 'faleceu'
        ? 'Sentimos muito ${pet.peloNome}. 🌈\n\nOs avisos ${pet.dele} vão parar, e a carteirinha e o histórico ficam guardados em "Pets que partiram".'
        : '${pet.ONome} vai para "Pets que partiram". Os avisos param e o histórico fica guardado.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(status == 'faleceu' ? '${pet.ONome} faleceu' : '${pet.ONome} foi ${pet.g('doado', 'doada')}'),
        content: Text(texto, style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirmar')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.guardarPet(pet.id, status);
      Notificacoes.sincronizar();
      estado.escolherPet(null);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu certo. Confira a internet.', erro: true);
    }
  }

  Future<void> _reativar() async {
    try {
      await repo.reativarPet(pet.id);
      Notificacoes.sincronizar();
      if (mounted) Navigator.pop(context);
    } on LimitePlano catch (e) {
      if (mounted) avisar(context, e.mensagem, erro: true);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu certo. Confira a internet.', erro: true);
    }
  }

  /// Excluir de vez: apaga TUDO. Pede confirmação com aviso claro.
  Future<void> _excluir() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Excluir ${pet.oNome} de vez?'),
        content: const Text(
            '⚠️ Todo o histórico será APAGADO e não dá para recuperar:\n\n'
            '• carteirinha de vacinas\n• lembretes e remédios\n• foto e plaquinha QR\n\n'
            'Se o pet faleceu ou foi doado e você quer guardar as lembranças, '
            'use "Faleceu" ou "Foi doado" em vez de excluir.',
            style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Cores.vermelho),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sim, apagar tudo')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.excluirPet(pet.id);
      Notificacoes.sincronizar();
      estado.escolherPet(null);
      if (mounted) {
        avisar(context, '${pet.nome} foi ${pet.g('excluído', 'excluída')}.');
        Navigator.pop(context);
      }
    } on LimitePlano catch (e) {
      if (mounted) avisar(context, e.mensagem, erro: true);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para excluir. Confira a internet.', erro: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final racas = pet.ehCachorro ? racasCachorro : racasGato;
    final listaRacas = racas.contains(_raca) ? racas : [_raca, ...racas];
    final fmt = DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(title: Text('Editar ${pet.nome}')),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(18), children: [
          Center(
            child: GestureDetector(
              onTap: _salvando ? null : _trocarFoto,
              child: Stack(children: [
                _fotoNova != null
                    ? ClipOval(child: Image.file(_fotoNova!, width: 120, height: 120, fit: BoxFit.cover))
                    : FotoPet(pet, tamanho: 120),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: Cores.laranja,
                    child: _salvando
                        ? const SizedBox(width: 18, height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Cores.branco))
                        : const Icon(Icons.photo_camera, color: Cores.branco),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 12),
          BotaoGrande('Trocar foto', altura: 56, aoApertar: _salvando ? null : _trocarFoto),
          const SizedBox(height: 8),
          if (!pet.ativo) ...[
            _aviso(pet.status == 'faleceu'
                ? '🌈 ${pet.ONome} está em "Pets que partiram". O histórico está guardado.'
                : '🏠 ${pet.ONome} foi ${pet.g('doado', 'doada')}. O histórico está guardado.'),
          ],
          _bloqueado(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _rotulo('Nome'),
            TextField(controller: _nome, enabled: plus, style: const TextStyle(fontSize: 19)),
            _rotulo('Raça'),
            DropdownButtonFormField<String>(
              initialValue: _raca,
              isExpanded: true,
              style: const TextStyle(fontSize: 19, color: Colors.black),
              items: [for (final r in listaRacas) DropdownMenuItem(value: r, child: Text(r))],
              onChanged: plus ? (v) => setState(() => _raca = v!) : null,
            ),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _rotulo(_aprox ? 'Idade aprox.' : 'Nascimento'),
                  if (_aprox)
                    Row(children: [
                      Expanded(child: TextField(controller: _anos, enabled: plus, keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 19), decoration: const InputDecoration(suffixText: 'anos'))),
                      const SizedBox(width: 6),
                      Expanded(child: TextField(controller: _meses, enabled: plus, keyboardType: TextInputType.number,
                          style: const TextStyle(fontSize: 19), decoration: const InputDecoration(suffixText: 'm'))),
                    ])
                  else
                  InkWell(
                    onTap: !plus
                        ? null
                        : () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: _nascimento,
                              firstDate: DateTime(DateTime.now().year - 30),
                              lastDate: DateTime.now(),
                              initialEntryMode: DatePickerEntryMode.input,
                            );
                            if (d != null) setState(() => _nascimento = d);
                          },
                    child: InputDecorator(
                      decoration: const InputDecoration(),
                      child: Text(fmt.format(_nascimento), style: const TextStyle(fontSize: 19)),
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
                    enabled: plus,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 19),
                  ),
                ]),
              ),
            ]),
            _rotulo('Sexo'),
            _escolha<String>({'macho': 'Macho', 'femea': 'Fêmea'}, _sexo,
                plus ? (v) => setState(() => _sexo = v) : null),
            _rotulo('Castrado?'),
            _escolha<bool>({true: 'Sim', false: 'Não'}, _castrado,
                plus ? (v) => setState(() => _castrado = v) : null),
            const SizedBox(height: 8),
            const Divider(height: 30),
            const Text('Mais detalhes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
            _rotulo('Sabe a data de nascimento?'),
            _escolha<bool>({false: 'Sei a data', true: 'Idade aproximada'}, _aprox,
                plus ? (v) => setState(() => _aprox = v) : null),
            _rotulo('Porte'),
            _chips(Pet.portes, _porte, plus ? (v) => setState(() => _porte = _porte == v ? null : v) : null),
            _rotulo('Microchip'),
            _escolha<String>({'tem': 'Tem', 'nao': 'Não tem', 'nao_sei': 'Não sei'}, _chip,
                plus ? (v) => setState(() => _chip = v) : null),
            if (_chip == 'tem') ...[
              const SizedBox(height: 8),
              TextField(controller: _chipNum, enabled: plus, keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 19),
                  decoration: const InputDecoration(hintText: 'Nº do microchip (opcional)')),
            ],
            _rotulo('Como está a saúde?'),
            _escolha<String>({'saudavel': '😊 Saudável', 'tratamento': '💊 Em tratamento'}, _saude,
                plus ? (v) => setState(() => _saude = v) : null),
          ])),
          const SizedBox(height: 18),
          if (!plus) ...[
            _aviso('🔒 Editar dados e remover pet é do Plus. No grátis, você pode trocar a foto.'),
            const SizedBox(height: 10),
            BotaoGrande('Conhecer o Plus',
                cor: Cores.verde,
                aoApertar: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const PlusTela()))),
          ] else ...[
            BotaoGrande('Salvar alterações',
                cor: Cores.verde, carregando: _salvando, altura: 66, aoApertar: _salvar),
            const SizedBox(height: 22),
            _cardRemover(),
          ],
          const SizedBox(height: 30),
        ]),
      ),
    );
  }

  Widget _cardRemover() => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Cores.branco,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFF3C7C6), width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Remover pet',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.vermelho)),
          const SizedBox(height: 4),
          if (pet.ativo) ...[
            const Text('O que aconteceu? (o histórico fica guardado)',
                style: TextStyle(fontSize: 15, color: Colors.black54)),
            const SizedBox(height: 10),
            BotaoGrande('🌈 Faleceu',
                cor: Cores.verde, contorno: true, altura: 56, aoApertar: () => _guardar('faleceu')),
            const SizedBox(height: 8),
            BotaoGrande('🏠 Foi doado',
                cor: Cores.verde, contorno: true, altura: 56, aoApertar: () => _guardar('doado')),
          ] else
            BotaoGrande('↩️ Voltar para meus pets',
                cor: Cores.verde, contorno: true, altura: 56, aoApertar: _reativar),
          const SizedBox(height: 14),
          BotaoGrande('🗑️ Excluir de vez (apaga tudo)',
              cor: Cores.vermelho, contorno: true, altura: 56, aoApertar: _excluir),
        ]),
      );

  Widget _bloqueado({required Widget child}) =>
      plus ? child : Opacity(opacity: 0.5, child: AbsorbPointer(child: child));

  Widget _aviso(String t) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(14)),
        child: Text(t, style: const TextStyle(fontSize: 15, color: Color(0xFF6B5200))),
      );

  Widget _rotulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 6),
        child: Text(plus ? t : '$t 🔒',
            style: const TextStyle(fontSize: 16, color: Colors.black54, fontWeight: FontWeight.w700)),
      );

  Widget _chips(Map<String, String> opcoes, String? atual, void Function(String)? mudar) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final e in opcoes.entries)
            GestureDetector(
              onTap: mudar == null ? null : () => mudar(e.key),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: e.key == atual ? const Color(0xFFFFF3E6) : Cores.branco,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: e.key == atual ? Cores.laranja : Colors.black12, width: 2),
                ),
                child: Text(e.value,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800,
                        color: e.key == atual ? const Color(0xFFB55400) : Colors.black87)),
              ),
            ),
        ],
      );

  Widget _escolha<T>(Map<T, String> opcoes, T atual, void Function(T)? mudar) => Row(
        children: [
          for (final e in opcoes.entries) ...[
            Expanded(
              child: GestureDetector(
                onTap: mudar == null ? null : () => mudar(e.key),
                child: Container(
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: e.key == atual ? const Color(0xFFFFF3E6) : Cores.branco,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                        color: e.key == atual ? Cores.laranja : const Color(0xFFDDDDDD), width: 2),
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
