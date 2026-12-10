import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/pet.dart';
import '../servicos/cuidados.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// 🚨 Prontuário de emergência: o que um veterinário precisa saber na hora.
/// Também aparece (sem o telefone do tutor) para quem escanear o QR da coleira.
class EmergenciaTela extends StatefulWidget {
  final Pet pet;
  const EmergenciaTela({super.key, required this.pet});
  @override
  State<EmergenciaTela> createState() => _EmergenciaTelaState();
}

class _EmergenciaTelaState extends State<EmergenciaTela> {
  static const _campos = [
    ('tipo_sangue', 'Tipo sanguíneo', 'Ex: DEA 1.1 negativo'),
    ('alergias', 'Alergias', 'Ex: frango, picada de pulga'),
    ('nao_pode', 'Não pode tomar', 'Ex: dipirona'),
    ('remedio', 'Remédio de uso contínuo', 'Ex: Apoquel 16mg, 1x ao dia'),
    ('vet_nome', 'Veterinário ou clínica', 'Ex: Clínica Vida Animal'),
    ('vet_fone', 'Telefone do veterinário', '(41) 3333-0000'),
    ('tutor_nome', 'Tutor para contato', 'Ex: Ana'),
    ('tutor_fone', 'Telefone do tutor', '(41) 99999-0000'),
  ];
  Map<String, dynamic>? _dados;
  bool _editando = false;
  final _ctl = <String, TextEditingController>{};

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final d = await Cuidados.emergencia(widget.pet.id);
      if (!mounted) return;
      setState(() {
        _dados = d;
        _editando = d.values.every((v) => '${v ?? ''}'.trim().isEmpty);
        for (final c in _campos) {
          _ctl[c.$1] = TextEditingController(text: '${d[c.$1] ?? ''}');
        }
      });
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'abrir a emergência'), erro: true);
    }
  }

  Future<void> _salvar() async {
    final d = {for (final c in _campos) c.$1: _ctl[c.$1]!.text.trim()}..removeWhere((_, v) => v.isEmpty);
    try {
      await Cuidados.salvarEmergencia(widget.pet.id, d);
      if (!mounted) return;
      setState(() {
        _dados = d;
        _editando = false;
      });
      avisar(context, 'Emergência salva! ✅');
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'salvar'), erro: true);
    }
  }

  void _ligar(String fone) {
    var n = fone.replaceAll(RegExp(r'\D'), '');
    if (n.length <= 11) n = '55$n';
    launchUrl(Uri.parse('tel:+$n'));
  }

  @override
  Widget build(BuildContext context) {
    final d = _dados;
    return Scaffold(
      appBar: AppBar(
        title: Text('🚨 Emergência · ${widget.pet.nome}'),
        backgroundColor: const Color(0xFFD32F2F),
        foregroundColor: Cores.branco,
        actions: [
          if (d != null && !_editando)
            IconButton(icon: const Icon(Icons.edit), onPressed: () => setState(() => _editando = true)),
        ],
      ),
      body: d == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (_editando) ...[
                const Text('Preencha o que souber. Pode deixar em branco o resto.',
                    style: TextStyle(fontSize: 16, color: Colors.black54)),
                const SizedBox(height: 8),
                for (final c in _campos) ...[
                  TextField(
                    controller: _ctl[c.$1],
                    style: const TextStyle(fontSize: 17),
                    keyboardType: c.$1.endsWith('fone') ? TextInputType.phone : TextInputType.text,
                    decoration: InputDecoration(labelText: c.$2, hintText: c.$3),
                  ),
                  const SizedBox(height: 10),
                ],
                BotaoGrande('Salvar', aoApertar: _salvar),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
                  child: Column(children: [
                    for (final c in _campos.where((c) => !c.$1.endsWith('fone') && c.$1 != 'tutor_nome'))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                              child: Text(c.$2, style: const TextStyle(fontSize: 16, color: Colors.black54))),
                          Expanded(
                            child: Text('${d[c.$1] ?? '—'}',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: c.$1 == 'nao_pode' ? const Color(0xFFD32F2F) : Colors.black87)),
                          ),
                        ]),
                      ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Row(children: [
                        const Expanded(child: Text('Peso', style: TextStyle(fontSize: 16, color: Colors.black54))),
                        Text('${widget.pet.pesoKg.toStringAsFixed(1).replaceAll('.', ',')} kg',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                if ('${d['vet_fone'] ?? ''}'.isNotEmpty)
                  BotaoGrande('📞 ${d['vet_nome'] ?? 'Veterinário'}', aoApertar: () => _ligar('${d['vet_fone']}')),
                if ('${d['tutor_fone'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  BotaoGrande('📞 Tutor: ${d['tutor_nome'] ?? ''}',
                      cor: Cores.verde, contorno: true, aoApertar: () => _ligar('${d['tutor_fone']}')),
                ],
                const SizedBox(height: 14),
                const Text(
                    'Quem escanear o QR da coleira também vê estes dados (menos o telefone do tutor).',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: Colors.black54)),
              ],
            ]),
    );
  }
}
