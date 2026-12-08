import 'package:flutter/material.dart';

import '../servicos/seguranca.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// Protege o app com a digital quando a opção estiver ligada.
/// Pede ao abrir o app e quando ele volta depois de 1 minuto fechado.
class Bloqueio extends StatefulWidget {
  final Widget child;
  const Bloqueio({super.key, required this.child});
  @override
  State<Bloqueio> createState() => _BloqueioState();
}

class _BloqueioState extends State<Bloqueio> with WidgetsBindingObserver {
  late bool _travado = Seguranca.digitalLigada;
  DateTime? _saiuEm;
  bool _pedindo = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_travado) WidgetsBinding.instance.addPostFrameCallback((_) => _destravar());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (!Seguranca.digitalLigada || _pedindo) return;
    if (s == AppLifecycleState.paused) _saiuEm = DateTime.now();
    if (s == AppLifecycleState.resumed && _saiuEm != null &&
        DateTime.now().difference(_saiuEm!) > const Duration(minutes: 1)) {
      setState(() => _travado = true);
      _destravar();
    }
  }

  Future<void> _destravar() async {
    if (_pedindo) return;
    _pedindo = true;
    final ok = await Seguranca.confirmar('Use sua digital para entrar no Pet em Dia');
    _pedindo = false;
    if (ok && mounted) setState(() => _travado = false);
  }

  @override
  Widget build(BuildContext context) {
    if (!_travado) return widget.child;
    return Scaffold(
      backgroundColor: Cores.verde,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const LogoPetEmDia(tamanho: 100),
            const SizedBox(height: 24),
            const Icon(Icons.fingerprint, size: 90, color: Cores.branco),
            const SizedBox(height: 12),
            const Text('Toque para entrar com a digital',
                textAlign: TextAlign.center,
                style: TextStyle(color: Cores.branco, fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 30),
            BotaoGrande('Entrar', altura: 72, aoApertar: _destravar),
          ]),
        ),
      ),
    );
  }
}
