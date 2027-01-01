import 'package:flutter/material.dart';

import '../servicos/auth_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Capa: 7 dias de Plus grátis, pets e "Começar grátis com Google" (sem preços).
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

  static const _chips = ['💉 Vacinas', '⏰ Remédios', '🩺 Consultas', '👨‍👩‍👧 Família junto', '🏷️ QR de perdido'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Cores.verde, Color(0xFF0E5A41), Color(0xFFFF8A1F)],
            stops: [0, 0.55, 1],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight - 36),
                child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Column(children: [
                    const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      LogoPetEmDia(tamanho: 46),
                      SizedBox(width: 10),
                      Text('Pet em Dia',
                          style: TextStyle(color: Cores.branco, fontSize: 28, fontWeight: FontWeight.w900)),
                    ]),
                    const SizedBox(height: 16),
                    Transform.rotate(
                      angle: -0.05,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD23F),
                          borderRadius: BorderRadius.circular(30),
                          boxShadow: const [BoxShadow(color: Color(0xFFB57F00), offset: Offset(0, 5))],
                        ),
                        child: const Text('🎁 7 DIAS DE PLUS GRÁTIS',
                            style: TextStyle(color: Cores.verde, fontSize: 19, fontWeight: FontWeight.w900)),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Image.asset('assets/marca/capa_pets.png', height: 210, fit: BoxFit.contain),
                    const SizedBox(height: 18),
                    const Text.rich(
                      TextSpan(children: [
                        TextSpan(text: 'Seu pet sempre em dia,\n'),
                        TextSpan(text: 'sem esquecer nada!', style: TextStyle(color: Color(0xFFFFD23F))),
                      ]),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Cores.branco, fontSize: 28, fontWeight: FontWeight.w900, height: 1.1,
                          shadows: [Shadow(color: Colors.black38, blurRadius: 12, offset: Offset(0, 3))]),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in _chips)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                                color: const Color(0xF2FFFFFF), borderRadius: BorderRadius.circular(20)),
                            child: Text(t,
                                style: const TextStyle(color: Cores.verde, fontSize: 15, fontWeight: FontWeight.w800)),
                          ),
                      ],
                    ),
                  ]),
                  Column(children: [
                    const SizedBox(height: 24),
                    BotaoGrande('Começar grátis com Google',
                        icone: Icons.account_circle,
                        cor: Cores.branco,
                        corTexto: Cores.verde,
                        altura: 68,
                        carregando: _carregando,
                        aoApertar: _entrar),
                    const SizedBox(height: 12),
                    const Text(
                        'Sem cartão e sem cobrança automática.\nDepois dos 7 dias, continua grátis no plano básico.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Cores.branco, fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.35)),
                    const SizedBox(height: 8),
                    const Text('Recebeu um código da família? Entre e use na próxima tela.',
                        textAlign: TextAlign.center, style: TextStyle(color: Color(0xDDFFFFFF), fontSize: 13.5)),
                  ]),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
