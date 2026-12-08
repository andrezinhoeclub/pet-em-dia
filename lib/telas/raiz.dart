import 'dart:async';

import 'package:flutter/material.dart';

import '../models/pet.dart';
import '../servicos/auth_servico.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import 'adicionar_pet_tela.dart';
import 'carteirinha_tela.dart';
import 'descontos_tela.dart';
import 'hoje_tela.dart';
import 'lembretes_tela.dart';
import 'meus_pets_tela.dart';
import 'permissao_tela.dart';

/// Depois do login: confere permissão de avisos e mostra o app.
class Raiz extends StatefulWidget {
  const Raiz({super.key});
  @override
  State<Raiz> createState() => _RaizState();
}

class _RaizState extends State<Raiz> {
  StreamSubscription? _subUsuario;
  bool? _temPermissao;

  @override
  void initState() {
    super.initState();
    AuthServico().garantirPerfil('');
    _subUsuario = repo.usuario().listen((u) {
      estado.atualizarUsuario(plus: u['plano'] == 'plus', nome: u['nome'] ?? '');
    });
    Notificacoes.temPermissao().then((ok) {
      if (!mounted) return;
      setState(() => _temPermissao = ok);
      if (ok) {
        Notificacoes.salvarToken();
        Notificacoes.sincronizar();
      }
    });
  }

  @override
  void dispose() {
    _subUsuario?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_temPermissao == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return StreamBuilder<List<Pet>>(
      stream: repo.meusPets(),
      builder: (context, snap) {
        final pets = snap.data ?? [];
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        // Primeiro acesso: cadastra o pet antes de tudo.
        if (pets.isEmpty) return const AdicionarPetTela(primeiro: true);

        if (estado.petAtivoId == null || !pets.any((p) => p.id == estado.petAtivoId)) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => estado.escolherPet(pets.first.id));
        }
        if (_temPermissao == false) {
          return PermissaoTela(
            nomePet: pets.first.nome,
            aoAtivar: () {
              setState(() => _temPermissao = true);
              Notificacoes.sincronizar();
            },
          );
        }
        return Shell(pets: pets);
      },
    );
  }
}

/// Barra de baixo com as 5 abas.
class Shell extends StatefulWidget {
  final List<Pet> pets;
  const Shell({super.key, required this.pets});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _aba = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final pet = widget.pets.firstWhere((p) => p.id == estado.petAtivoId,
            orElse: () => widget.pets.first);
        final telas = [
          HojeTela(pet: pet, irPara: (i) => setState(() => _aba = i)),
          MeusPetsTela(pets: widget.pets, aoEscolher: () => setState(() => _aba = 0)),
          CarteirinhaTela(pet: pet),
          LembretesTela(pet: pet),
          const DescontosTela(),
        ];
        return Scaffold(
          body: IndexedStack(index: _aba, children: telas),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _aba,
            height: 74,
            onDestinationSelected: (i) => setState(() => _aba = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_rounded, size: 30), label: 'Hoje'),
              NavigationDestination(icon: Icon(Icons.pets, size: 28), label: 'Pets'),
              NavigationDestination(icon: Icon(Icons.vaccines, size: 28), label: 'Carteirinha'),
              NavigationDestination(icon: Icon(Icons.alarm, size: 28), label: 'Lembretes'),
              NavigationDestination(icon: Icon(Icons.local_offer, size: 28), label: 'Descontos'),
            ],
          ),
        );
      },
    );
  }
}
