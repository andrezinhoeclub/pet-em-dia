import 'package:flutter/material.dart';

import '../servicos/auth_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Entrar com Google. Um toque, sem senha.
class LoginTela extends StatefulWidget {
  const LoginTela({super.key});
  @override
  State<LoginTela> createState() => _LoginTelaState();
}

class _LoginTelaState extends State<LoginTela> {
  bool _carregando = false;

  Future<void> _entrar() async {
    setState(() => _carregando = true);
    try {
      await AuthServico().entrarComGoogle();
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para entrar. Confira a internet.', erro: true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Cores.verde,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const LogoPetEmDia(tamanho: 120),
            const SizedBox(height: 18),
            const Text('Pet em Dia',
                style: TextStyle(color: Cores.branco, fontSize: 38, fontWeight: FontWeight.w900)),
            const Text('Seu pet em dia, sem papel, sem stress.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 18)),
            const SizedBox(height: 48),
            BotaoGrande('Entrar com Google',
                icone: Icons.account_circle,
                cor: Cores.branco,
                corTexto: Cores.verde,
                altura: 76,
                carregando: _carregando,
                aoApertar: _entrar),
            const SizedBox(height: 14),
            const Text('Use a mesma conta do Google do seu celular.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 16)),
          ]),
        ),
      ),
    );
  }
}
