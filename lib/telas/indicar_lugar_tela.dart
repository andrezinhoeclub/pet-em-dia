import 'package:flutter/material.dart';

import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Cliente indica um veterinário ou petshop para entrar no Pet em Dia.
class IndicarLugarTela extends StatefulWidget {
  const IndicarLugarTela({super.key});
  @override
  State<IndicarLugarTela> createState() => _IndicarLugarTelaState();
}

class _IndicarLugarTelaState extends State<IndicarLugarTela> {
  String _tipo = 'veterinario';
  final _nome = TextEditingController();
  final _cidade = TextEditingController();
  final _telefone = TextEditingController();
  final _contato = TextEditingController();
  final _motivo = TextEditingController();
  bool _enviando = false;

  Future<void> _enviar() async {
    if (_nome.text.trim().isEmpty) {
      avisar(context, 'Escreva o nome do lugar.', erro: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      await repo.indicarLugar(
        tipo: _tipo,
        nome: _nome.text,
        cidade: _cidade.text,
        telefone: _telefone.text,
        contato: _contato.text,
        motivo: _motivo.text,
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Obrigado! 💚'),
          content: const Text(
              'Recebemos sua indicação. Vamos conversar com o lugar para ele fazer parte do Pet em Dia.',
              style: TextStyle(fontSize: 17)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
        ),
      );
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        avisar(context, 'Não deu para enviar agora. Confira a internet e tente de novo.', erro: true);
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Widget _campo(String rotulo, TextEditingController c,
      {String? dica, TextInputType? teclado, int linhas = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        keyboardType: teclado,
        maxLines: linhas,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(fontSize: 18),
        decoration: InputDecoration(labelText: rotulo, hintText: dica),
      ),
    );
  }

  Widget _opcao(String valor, String texto) {
    final sel = _tipo == valor;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tipo = valor),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFFFF3E6) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? Cores.laranja : const Color(0xFFDDDDDD), width: 2),
          ),
          alignment: Alignment.center,
          child: Text(texto,
              style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: sel ? const Color(0xFFB55400) : Colors.black87)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Indicar um lugar')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
            'Indique um lugar que você confia. A gente entra em contato para ele fazer parte do Pet em Dia. 🐾',
            style: TextStyle(fontSize: 16, color: Colors.black87)),
        const SizedBox(height: 14),
        Row(children: [
          _opcao('petshop', '🏪 Petshop'),
          const SizedBox(width: 10),
          _opcao('veterinario', '🩺 Veterinário'),
        ]),
        const SizedBox(height: 16),
        _campo('Nome do lugar', _nome, dica: 'Clínica Vet Amigo'),
        _campo('Cidade', _cidade, dica: 'Pinhais'),
        _campo('WhatsApp ou telefone (se souber)', _telefone,
            dica: '(41) 99999-0000', teclado: TextInputType.phone),
        _campo('Instagram ou endereço (opcional)', _contato, dica: '@vetamigo'),
        _campo('Por que você indica? (opcional)', _motivo, linhas: 3),
        const SizedBox(height: 6),
        BotaoGrande('Enviar indicação', carregando: _enviando, aoApertar: _enviando ? null : _enviar),
        const SizedBox(height: 20),
      ]),
    );
  }
}
