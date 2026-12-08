import 'package:supabase_flutter/supabase_flutter.dart';

import 'repositorio.dart';
import 'seguranca.dart';

/// Entrar com Google (pelo Supabase). Sem senha para lembrar.
class AuthServico {
  GoTrueClient get _auth => Supabase.instance.client.auth;

  /// Endereço para onde o Google devolve depois do login.
  /// Precisa estar em Supabase → Authentication → URL Configuration → Redirect URLs.
  static const retorno = 'br.com.petemdia://login-callback';

  Stream<AuthState> get mudancas => _auth.onAuthStateChange;
  User? get atual => _auth.currentUser;

  Future<void> entrarComGoogle() async {
    await _auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: retorno,
      authScreenLaunchMode: LaunchMode.externalApplication,
      // Já sugere a última conta usada: não precisa escolher de novo.
      queryParams: {
        if (Seguranca.ultimoEmail != null) 'login_hint': Seguranca.ultimoEmail!,
      },
    );
  }

  Future<void> sair() async {
    await Seguranca.lembrarEmail(_auth.currentUser?.email);
    await repo.limpar();
    await _auth.signOut();
  }
}
