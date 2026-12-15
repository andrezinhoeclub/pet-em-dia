import 'package:flutter/material.dart';

import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Cliente indica um veterinário, petshop ou hotel para entrar no Pet em Dia.
class IndicarLugarTela extends StatefulWidget {
  final String tipoInicial; // 'veterinario' | 'petshop' | 'hotel'
  const IndicarLugarTela({super.key, this.tipoInicial = 'veterinario'});
  @override
  State<IndicarLugarTela> createState() => _IndicarLugarTelaState();
}

class _IndicarLugarTelaState extends State<IndicarLugarTela> {
  late String _tipo = widget.tipoInicial;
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
      await repo.marcarIndicou();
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
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
          decoration: BoxDecoration(
            color: sel ? const Color(0xFFFFF3E6) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: sel ? Cores.laranja : const Color(0xFFDDDDDD), width: 2),
          ),
          alignment: Alignment.center,
          child: Text(texto,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 16,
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
          _opcao('veterinario', '🩺 Vet'),
          const SizedBox(width: 10),
          _opcao('hotel', '🏨 Hotel'),
        ]),
        const SizedBox(height: 16),
        _campo('Nome do lugar', _nome,
            dica: _tipo == 'hotel' ? 'Hotelzinho Patas' : _tipo == 'petshop' ? 'Pet Shop Amigo' : 'Clínica Vet Amigo'),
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


/// Cartão laranja chamativo: "Traga quem cuida do seu pet".
/// [compacto] = faixa da aba Parceiros (um botão só, sempre aparece).
class CartaoIndicar extends StatefulWidget {
  final String? nomePet; // já com o artigo: "do Thor" / "da Mel"
  final bool compacto;
  const CartaoIndicar({super.key, this.nomePet, this.compacto = false});

  @override
  State<CartaoIndicar> createState() => _CartaoIndicarState();
}

class _CartaoIndicarState extends State<CartaoIndicar> {
  late bool _mostrar = widget.compacto || repo.mostrarCartaoIndicar;

  Future<void> _abrir(String tipo) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => IndicarLugarTela(tipoInicial: tipo)));
    if (mounted && !widget.compacto) setState(() => _mostrar = repo.mostrarCartaoIndicar);
  }

  Widget _botao(String tipo, String texto) => Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _abrir(tipo),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
              child: Text(texto,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFFB55400))),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (!_mostrar) return const SizedBox.shrink();
    final titulo = widget.compacto
        ? 'Seu vet, petshop ou hotel não está aqui?'
        : '🤝 Traga quem cuida ${widget.nomePet ?? 'do seu pet'}';
    final texto = widget.compacto
        ? 'Indique em 1 minuto. A gente convida e você ganha as promoções dele no app.'
        : 'Indique seu veterinário, petshop ou hotel. Assim eles aparecem no app com promoções para você.';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Cores.laranja, Color(0xFFFF9A3D)]),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [BoxShadow(color: const Color(0x59FF7A00), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Text(titulo,
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
          ),
          if (!widget.compacto)
            GestureDetector(
              onTap: () async {
                await repo.adiarCartaoIndicar();
                if (mounted) setState(() => _mostrar = false);
              },
              child: Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
                child: const Text('Agora não ✕', style: TextStyle(color: Colors.white, fontSize: 13)),
              ),
            ),
        ]),
        const SizedBox(height: 6),
        Text(texto, style: const TextStyle(color: Colors.white, fontSize: 15)),
        const SizedBox(height: 12),
        Row(children: widget.compacto
            ? [_botao('veterinario', '➕ Indicar um lugar')]
            : [
                _botao('veterinario', '🩺 Vet'),
                const SizedBox(width: 8),
                _botao('petshop', '🏪 Petshop'),
                const SizedBox(width: 8),
                _botao('hotel', '🏨 Hotel'),
              ]),
      ]),
    );
  }
}
