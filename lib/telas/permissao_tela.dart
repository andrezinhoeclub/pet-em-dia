import 'package:flutter/material.dart';

import '../servicos/notificacoes.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// "Ativar avisos do Thor". Não tem botão de pular nem de voltar.
class PermissaoTela extends StatefulWidget {
  final String nomePet;
  final bool femea;
  final VoidCallback aoAtivar;
  const PermissaoTela({super.key, required this.nomePet, this.femea = false, required this.aoAtivar});

  @override
  State<PermissaoTela> createState() => _PermissaoTelaState();
}

class _PermissaoTelaState extends State<PermissaoTela> {
  bool _negou = false;

  Future<void> _ativar() async {
    final ok = await Notificacoes.pedirPermissao();
    if (ok) {
      widget.aoAtivar();
    } else {
      setState(() => _negou = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nome = widget.nomePet.isEmpty ? 'seu pet' : widget.nomePet;
    final o = widget.nomePet.isEmpty || !widget.femea ? 'o' : 'a';
    final doo = widget.nomePet.isEmpty || !widget.femea ? 'do' : 'da';
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: Cores.verde,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Text('🔔', style: TextStyle(fontSize: 100)),
              const SizedBox(height: 18),
              Text('Sem avisos, $o $nome pode ficar sem remédio',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Cores.branco, fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              const Text(
                  'A gente avisa vacina, vermífugo e remédio na hora certa, mesmo sem internet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 18)),
              const SizedBox(height: 34),
              BotaoGrande('Ativar avisos $doo $nome', aoApertar: _ativar, altura: 84),
              if (_negou) ...[
                const SizedBox(height: 18),
                const Text(
                    'Os avisos ficaram bloqueados. Abra Configurações do celular → '
                    'Apps → Pet em Dia → Notificações → Permitir. Depois toque no botão de novo.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Cores.amarelo, fontSize: 17, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}
