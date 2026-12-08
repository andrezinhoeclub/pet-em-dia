import 'package:flutter/foundation.dart';

/// Estado simples do app: qual pet está selecionado e o plano do usuário.
class EstadoApp extends ChangeNotifier {
  String? _petAtivoId;
  bool _plus = false;
  String _nomeUsuario = '';

  String? get petAtivoId => _petAtivoId;
  bool get plus => _plus;
  String get nomeUsuario => _nomeUsuario;

  void escolherPet(String? id) {
    if (id == _petAtivoId) return;
    _petAtivoId = id;
    notifyListeners();
  }

  void atualizarUsuario({required bool plus, required String nome}) {
    if (plus == _plus && nome == _nomeUsuario) return;
    _plus = plus;
    _nomeUsuario = nome;
    notifyListeners();
  }
}

final estado = EstadoApp();

/// Limites do plano grátis.
class Limites {
  static const petsGratis = 1;
  static const lembretesGratis = 1;
}
