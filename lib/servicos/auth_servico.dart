import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Entrada pelo celular (código por SMS). Sem senha para lembrar.
class AuthServico {
  final _auth = FirebaseAuth.instance;
  String? _verificationId;

  Stream<User?> get usuario => _auth.authStateChanges();
  User? get atual => _auth.currentUser;

  /// [telefone] no formato 41999998888 (DDD + número).
  Future<void> enviarCodigo({
    required String telefone,
    required void Function() codigoEnviado,
    required void Function(String erro) erro,
  }) async {
    final soNumeros = telefone.replaceAll(RegExp(r'\D'), '');
    await _auth.verifyPhoneNumber(
      phoneNumber: '+55$soNumeros',
      timeout: const Duration(seconds: 60),
      verificationCompleted: (cred) async {
        // Android às vezes lê o SMS sozinho.
        await _auth.signInWithCredential(cred);
      },
      verificationFailed: (e) => erro(_traduzir(e.code)),
      codeSent: (id, _) {
        _verificationId = id;
        codigoEnviado();
      },
      codeAutoRetrievalTimeout: (id) => _verificationId = id,
    );
  }

  Future<void> confirmarCodigo(String codigo, String nome) async {
    if (_verificationId == null) throw 'Peça o código de novo.';
    final cred = PhoneAuthProvider.credential(
        verificationId: _verificationId!, smsCode: codigo.trim());
    final r = await _auth.signInWithCredential(cred);
    await _criarPerfil(r.user!, nome);
  }

  Future<void> garantirPerfil(String nome) async {
    final u = _auth.currentUser;
    if (u != null) await _criarPerfil(u, nome);
  }

  Future<void> _criarPerfil(User u, String nome) async {
    final ref = FirebaseFirestore.instance.collection('usuarios').doc(u.uid);
    final snap = await ref.get();
    if (!snap.exists) {
      await ref.set({
        'nome': nome.trim(),
        'telefone': u.phoneNumber,
        'plano': 'gratis', // só a Cloud Function muda para 'plus'
        'criadoEm': FieldValue.serverTimestamp(),
        'fcmTokens': [],
      });
    } else if (nome.trim().isNotEmpty) {
      await ref.update({'nome': nome.trim()});
    }
  }

  Future<void> sair() => _auth.signOut();

  String _traduzir(String code) => switch (code) {
        'invalid-phone-number' => 'Número inválido. Use DDD + número.',
        'too-many-requests' => 'Muitas tentativas. Tente daqui a pouco.',
        'network-request-failed' => 'Sem internet. Conecte e tente de novo.',
        _ => 'Não deu certo ($code). Tente de novo.',
      };
}
