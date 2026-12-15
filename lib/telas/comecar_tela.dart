import 'package:flutter/material.dart';

import '../servicos/estado_app.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/familia_pausada.dart';
import 'adicionar_pet_tela.dart';

/// Primeira vez: entrar com o código da família OU cadastrar o próprio pet.
class ComecarTela extends StatefulWidget {
  const ComecarTela({super.key});
  @override
  State<ComecarTela> createState() => _ComecarTelaState();
}

class _ComecarTelaState extends State<ComecarTela> {
  final _codigo = TextEditingController();
  bool _entrando = false;

  Future<void> _entrarNaFamilia() async {
    final c = _codigo.text.trim().toUpperCase();
    if (c.length < 6) return avisar(context, 'O código tem 6 letras/números.', erro: true);
    setState(() => _entrando = true);
    try {
      await repo.entrarNaFamilia(c, estado.nomeUsuario);
      await repo.recarregarPets(); // traz o pet da família na hora
      if (mounted) avisar(context, 'Pronto! Agora você faz parte da família do pet. 💚');
    } catch (_) {
      if (mounted) avisar(context, 'Código inválido ou vencido. Peça um novo.', erro: true);
    } finally {
      if (mounted) setState(() => _entrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final nome = estado.nomeUsuario.split(' ').first;
    return Scaffold(
      appBar: AppBar(
        title: Text(nome.isEmpty ? 'Bem-vindo! 👋' : 'Bem-vindo, $nome! 👋'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(padding: const EdgeInsets.all(18), children: [
        const AvisoFamiliaPausada(),
        const Text('Como você quer começar?',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Cores.verde)),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Cores.branco,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Cores.laranja, width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('🎟️ Recebi um convite da família',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Digite o código que te mandaram para ver o pet da família.',
                style: TextStyle(fontSize: 15, color: Colors.black54)),
            const SizedBox(height: 12),
            TextField(
              controller: _codigo,
              textAlign: TextAlign.center,
              textCapitalization: TextCapitalization.characters,
              maxLength: 6,
              style: const TextStyle(fontSize: 28, letterSpacing: 8, fontWeight: FontWeight.w900),
              decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
            ),
            const SizedBox(height: 10),
            BotaoGrande('Entrar na família', carregando: _entrando, aoApertar: _entrarNaFamilia),
          ]),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Text('ou',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, color: Colors.black45, fontWeight: FontWeight.w700)),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration:
              BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('🐾 Cadastrar meu pet',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Foto, nome, raça e nascimento. A carteirinha de vacinas é montada sozinha.',
                style: TextStyle(fontSize: 15, color: Colors.black54)),
            const SizedBox(height: 12),
            BotaoGrande('Cadastrar pet',
                cor: Cores.verde,
                aoApertar: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const AdicionarPetTela()))),
          ]),
        ),
      ]),
    );
  }
}
