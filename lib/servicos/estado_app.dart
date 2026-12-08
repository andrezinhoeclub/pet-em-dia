import 'package:flutter/foundation.dart';

/// Estado simples do app: qual pet está selecionado e o plano do usuário.
class EstadoApp extends ChangeNotifier {
  String? _petAtivoId;
  bool _plus = false;
  String _nomeUsuario = '';
  DateTime? _planoAte;
  bool _plusProprio = false;
  bool _podeDividir = false;
  String? _divididoCom;
  String? _ganhouDe;

  String? get petAtivoId => _petAtivoId;
  bool get plus => _plus;
  String get nomeUsuario => _nomeUsuario;
  DateTime? get planoAte => _planoAte;
  /// Plus da própria conta (pago ou liberado no painel).
  bool get plusProprio => _plusProprio;
  /// Plus pago: pode dividir com 1 pessoa da família.
  bool get podeDividir => _podeDividir;
  /// Quem ganhou o meu Plus (1º familiar).
  String? get divididoCom => _divididoCom;
  /// Quem dividiu o Plus comigo.
  String? get ganhouDe => _ganhouDe;

  void escolherPet(String? id) {
    if (id == _petAtivoId) return;
    _petAtivoId = id;
    notifyListeners();
  }

  void atualizarUsuario({required bool plus, required String nome, DateTime? planoAte}) {
    if (plus == _plus && nome == _nomeUsuario && planoAte == _planoAte) return;
    _plus = plus;
    _nomeUsuario = nome;
    _planoAte = planoAte;
    notifyListeners();
  }
}

extension PlanoServidor on EstadoApp {
  /// Junta o plano próprio com o Plus que alguém dividiu.
  void aplicarPlano(Map<String, dynamic> p) {
    _plusProprio = p['proprio'] == true;
    _podeDividir = p['pode_dividir'] == true;
    _divididoCom = p['dividido_com'] as String?;
    _ganhouDe = p['ganhou_de'] as String?;
    _plus = p['plus'] == true;
    notifyListeners();
  }
}

final estado = EstadoApp();

/// Limites do plano grátis.
class Limites {
  static const petsGratis = 1;
  static const lembretesGratis = 1;
}
