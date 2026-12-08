import 'package:flutter/material.dart';

import '../servicos/auth_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Entrar com o celular. Sem senha.
class LoginTela extends StatefulWidget {
  const LoginTela({super.key});
  @override
  State<LoginTela> createState() => _LoginTelaState();
}

class _LoginTelaState extends State<LoginTela> {
  final _auth = AuthServico();
  final _nome = TextEditingController();
  final _tel = TextEditingController();
  final _codigo = TextEditingController();
  bool _esperandoCodigo = false;
  bool _carregando = false;

  Future<void> _enviar() async {
    if (_nome.text.trim().isEmpty) return avisar(context, 'Escreva seu nome.', erro: true);
    if (_tel.text.replaceAll(RegExp(r'\D'), '').length < 10) {
      return avisar(context, 'Escreva o celular com DDD.', erro: true);
    }
    setState(() => _carregando = true);
    await _auth.enviarCodigo(
      telefone: _tel.text,
      codigoEnviado: () => setState(() {
        _esperandoCodigo = true;
        _carregando = false;
      }),
      erro: (e) {
        setState(() => _carregando = false);
        avisar(context, e, erro: true);
      },
    );
    // Se o Android entrou sozinho (leu o SMS), cria o perfil.
    await _auth.garantirPerfil(_nome.text);
  }

  Future<void> _confirmar() async {
    setState(() => _carregando = true);
    try {
      await _auth.confirmarCodigo(_codigo.text, _nome.text);
    } catch (e) {
      if (mounted) avisar(context, 'Código errado. Confira o SMS.', erro: true);
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Cores.verde,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          const SizedBox(height: 30),
          const Center(child: LogoPetEmDia(tamanho: 110)),
          const SizedBox(height: 16),
          const Text('Pet em Dia',
              textAlign: TextAlign.center,
              style: TextStyle(color: Cores.branco, fontSize: 36, fontWeight: FontWeight.w900)),
          const Text('Seu pet em dia, sem papel, sem stress.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 18)),
          const SizedBox(height: 36),
          if (!_esperandoCodigo) ...[
            _campo(_nome, 'Seu nome', TextInputType.name),
            const SizedBox(height: 14),
            _campo(_tel, 'Celular com DDD (ex: 41 99999-8888)', TextInputType.phone),
            const SizedBox(height: 22),
            BotaoGrande('Receber código por SMS',
                aoApertar: _enviar, carregando: _carregando, altura: 72),
          ] else ...[
            const Text('Digite o código que chegou por SMS',
                textAlign: TextAlign.center,
                style: TextStyle(color: Cores.branco, fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            TextField(
              controller: _codigo,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              maxLength: 6,
              style: const TextStyle(fontSize: 32, letterSpacing: 10, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(counterText: ''),
            ),
            const SizedBox(height: 18),
            BotaoGrande('Entrar', aoApertar: _confirmar, carregando: _carregando, altura: 72),
            TextButton(
              onPressed: () => setState(() => _esperandoCodigo = false),
              child: const Text('Trocar número',
                  style: TextStyle(color: Cores.branco, fontSize: 17)),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _campo(TextEditingController c, String dica, TextInputType tipo) => TextField(
        controller: c,
        keyboardType: tipo,
        style: const TextStyle(fontSize: 20),
        decoration: InputDecoration(hintText: dica),
      );
}
