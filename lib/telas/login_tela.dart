import 'package:flutter/material.dart';

import '../config.dart';
import '../servicos/auth_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Boas-vindas: o que o app faz, os planos e "Entrar com Google".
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

  static const _funcoes = [
    ('💉', 'Carteirinha de vacina digital'),
    ('⏰', 'Lembrete de remédio, vermífugo e banho'),
    ('👨‍👩‍👧', 'Família avisada se esquecerem o remédio'),
    ('🏷️', 'Plaquinha QR se o pet se perder'),
    ('🏪', 'Descontos em petshops e veterinários'),
  ];

  @override
  Widget build(BuildContext context) {
    const branco70 = Color(0xCCFFFFFF);
    return Scaffold(
      backgroundColor: Cores.verde,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(22, 26, 22, 22), children: [
          const Row(children: [
            LogoPetEmDia(tamanho: 56),
            SizedBox(width: 12),
            Text('Pet em Dia',
                style: TextStyle(color: Cores.branco, fontSize: 30, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 6),
          const Text('Seu pet em dia, sem papel, sem stress.',
              style: TextStyle(color: branco70, fontSize: 18)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              for (final (e, t) in _funcoes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    Text(e, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Text(t,
                            style: const TextStyle(color: Cores.branco, fontSize: 17))),
                  ]),
                ),
            ]),
          ),
          const SizedBox(height: 14),
          IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _plano(
                titulo: 'Grátis',
                preco: 'R\$ 0',
                itens: ['1 pet', 'Carteirinha de vacinas', '1 lembrete', 'Trocar foto do pet'],
                destaque: false,
              )),
              const SizedBox(width: 10),
              Expanded(child: _plano(
                titulo: 'Plus ⭐',
                preco: '$precoPlusMensal\nou $precoPlusAnual',
                itens: ['Pets ilimitados', 'Família recebe avisos', 'QR de perdido e PDF',
                  'Estoque de ração', 'Editar e remover pet', '+1 da família grátis'],
                destaque: true,
              )),
            ]),
          ),
          const SizedBox(height: 22),
          BotaoGrande('Entrar com Google',
              icone: Icons.account_circle,
              cor: Cores.branco,
              corTexto: Cores.verde,
              altura: 72,
              carregando: _carregando,
              aoApertar: _entrar),
          const SizedBox(height: 12),
          const Text('Recebeu um convite da família? Entre e use o código na próxima tela.',
              textAlign: TextAlign.center, style: TextStyle(color: branco70, fontSize: 15)),
        ]),
      ),
    );
  }

  Widget _plano({
    required String titulo,
    required String preco,
    required List<String> itens,
    required bool destaque,
  }) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: destaque ? const Color(0xFFFFF3E6) : Cores.branco,
          borderRadius: BorderRadius.circular(18),
          border: destaque ? Border.all(color: Cores.laranja, width: 2) : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo,
              style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: destaque ? const Color(0xFFB55400) : Cores.verde)),
          Text(preco, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          for (final i in itens)
            Text('• $i', style: const TextStyle(fontSize: 14, color: Colors.black87)),
        ]),
      );
}
