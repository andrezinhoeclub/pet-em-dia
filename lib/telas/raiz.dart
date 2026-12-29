import 'dart:async';

import 'package:flutter/material.dart';

import '../models/pet.dart';
import '../servicos/atualizacao.dart';
import '../servicos/compras.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import 'comecar_tela.dart';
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

class _RaizState extends State<Raiz> with WidgetsBindingObserver {
  StreamSubscription? _subUsuario;
  bool? _temPermissao;

  @override
  void initState() {
    super.initState();
    _subUsuario = repo.usuario().listen((u) {
      final ate = DateTime.tryParse('${u['plano_ate'] ?? ''}');
      final plus = u['plano'] == 'plus' && (ate == null || ate.isAfter(DateTime.now()));
      estado.atualizarUsuario(plus: plus, nome: u['nome'] ?? '', planoAte: ate?.toLocal());
      _conferirPlano();
    });
    WidgetsBinding.instance.addObserver(this);
    // Renovação do Plus pela Google: confere as assinaturas ao abrir o app.
    Notificacoes.contarNaoLidos();
    Compras.iniciar();
    Compras.restaurar();
    Future.delayed(const Duration(seconds: 4), Atualizacao.verificar);
    Notificacoes.temPermissao().then((ok) {
      if (!mounted) return;
      setState(() => _temPermissao = ok);
      if (ok) {
        Notificacoes.salvarToken();
        Notificacoes.sincronizar();
      }
    });
  }

  /// Pergunta ao servidor se alguém dividiu o Plus com esta conta.
  Future<void> _conferirPlano() async {
    final p = await repo.meuPlano();
    if (p != null) estado.aplicarPlano(p);
  }

  /// Voltou para o app: refaz os alarmes (pega lembretes que a família
  /// criou em outro celular) e confere o plano.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    if (_temPermissao == true) Notificacoes.sincronizar();
    _conferirPlano();
    Notificacoes.contarNaoLidos();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
        final todos = snap.data ?? [];
        final pets = todos.where((p) => p.ativo).toList();
        if (!snap.hasData) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        // Primeiro acesso: código da família OU cadastrar o pet.
        if (pets.isEmpty) return const ComecarTela();

        if (estado.petAtivoId == null || !pets.any((p) => p.id == estado.petAtivoId)) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => estado.escolherPet(pets.first.id));
        }
        if (_temPermissao == false) {
          return PermissaoTela(
            nomePet: pets.first.nome,
            femea: pets.first.femea,
            aoAtivar: () {
              setState(() => _temPermissao = true);
              Notificacoes.sincronizar();
            },
          );
        }
        return Shell(pets: pets, todos: todos);
      },
    );
  }
}

/// Barra de baixo com as 5 abas.
class Shell extends StatefulWidget {
  final List<Pet> pets; // só os ativos
  final List<Pet> todos; // inclui os que partiram / foram doados
  const Shell({super.key, required this.pets, required this.todos});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _aba = 0;

  @override
  void initState() {
    super.initState();
    Notificacoes.abaPedida.addListener(_irParaAbaPedida);
    final a = Notificacoes.abaPedida.value;
    if (a != null) {
      _aba = a;
      Notificacoes.abaPedida.value = null;
    }
  }

  void _irParaAbaPedida() {
    final a = Notificacoes.abaPedida.value;
    if (a == null) return;
    Notificacoes.abaPedida.value = null;
    if (mounted) setState(() => _aba = a);
  }

  @override
  void dispose() {
    Notificacoes.abaPedida.removeListener(_irParaAbaPedida);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final pet = widget.pets.firstWhere((p) => p.id == estado.petAtivoId,
            orElse: () => widget.pets.first);
        final telas = [
          HojeTela(pet: pet, pets: widget.pets, irPara: (i) => setState(() => _aba = i)),
          MeusPetsTela(pets: widget.pets, guardados: widget.todos.where((p) => !p.ativo).toList(), aoEscolher: () => setState(() => _aba = 0)),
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
              NavigationDestination(icon: Icon(Icons.local_offer, size: 28), label: 'Parceiros'),
            ],
          ),
        );
      },
    );
  }
}
