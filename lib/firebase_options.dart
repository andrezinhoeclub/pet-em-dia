// Firebase do Pet em Dia — usado SÓ para entregar notificações push.
// Plano Spark (grátis, sem cartão). Estes dados não são secretos:
// identificam o app, como em qualquer app Android publicado.
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (defaultTargetPlatform == TargetPlatform.android) return android;
    // iPhone ainda não configurado: o app segue sem push.
    throw UnsupportedError('Push ainda não configurado para esta plataforma.');
  }

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyACh0NVuoeU5CoBfvF5SQ3Ht3H7JRVwH60',
    appId: '1:972636767842:android:42176552b7e0b09e55b33b',
    messagingSenderId: '972636767842',
    projectId: 'pet-em-dia-1e5de',
    storageBucket: 'pet-em-dia-1e5de.firebasestorage.app',
  );
}
