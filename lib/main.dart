import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'firebase_options.dart';
import 'servicos/notificacoes.dart';
import 'tema.dart';
import 'telas/login_tela.dart';
import 'telas/raiz.dart';

/// Push que chega com o app FECHADO: o próprio sistema mostra.
@pragma('vm:entry-point')
Future<void> _pushEmSegundoPlano(RemoteMessage msg) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Obs.: o Firestore já guarda os dados no celular (modo offline) por padrão
  // no Android e iPhone. Quando a internet volta, sincroniza sozinho.
  FirebaseMessaging.onBackgroundMessage(_pushEmSegundoPlano);
  await initializeDateFormatting('pt_BR');
  await Notificacoes.iniciar();
  runApp(const PetEmDiaApp());
}

class PetEmDiaApp extends StatelessWidget {
  const PetEmDiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Pet em Dia',
      debugShowCheckedModeBanner: false,
      theme: temaPetEmDia(),
      locale: const Locale('pt', 'BR'),
      supportedLocales: const [Locale('pt', 'BR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Letra nunca menor que o padrão, mesmo se o celular estiver "pequeno".
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final escala = mq.textScaler.scale(1).clamp(1.0, 1.4).toDouble();
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(escala)),
          child: child!,
        );
      },
      home: StreamBuilder<User?>(
        stream: FirebaseAuth.instance.authStateChanges(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return snap.data == null ? const LoginTela() : const Raiz();
        },
      ),
    );
  }
}
