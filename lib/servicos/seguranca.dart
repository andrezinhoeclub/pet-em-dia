import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Entrar com a digital (ou rosto) + lembrar a conta Google usada.
class Seguranca {
  static final _auth = LocalAuthentication();
  static late SharedPreferences _prefs;

  static Future<void> iniciar() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static bool get digitalLigada => _prefs.getBool('usar_digital') ?? false;
  static Future<void> ligarDigital(bool v) => _prefs.setBool('usar_digital', v);

  /// E-mail da última conta Google (para não pedir para escolher de novo).
  static String? get ultimoEmail => _prefs.getString('ultimo_email');
  static Future<void> lembrarEmail(String? email) async {
    if (email != null && email.isNotEmpty) await _prefs.setString('ultimo_email', email);
  }

  /// O celular tem digital/rosto cadastrado?
  static Future<bool> disponivel() async {
    try {
      return await _auth.isDeviceSupported() && await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  /// Pede a digital. Se o celular não tiver, aceita a senha/padrão da tela.
  static Future<bool> confirmar(String motivo) async {
    try {
      return await _auth.authenticate(localizedReason: motivo);
    } catch (_) {
      return false;
    }
  }
}
