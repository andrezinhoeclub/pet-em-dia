import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'firebase_options.dart';
import 'servicos/notificacoes.dart';
import 'servicos/repositorio.dart';
import 'servicos/seguranca.dart';
import 'tema.dart';
import 'telas/bloqueio.dart';
import 'telas/login_tela.dart';
import 'telas/raiz.dart';

/// Push que chega com o app FECHADO: o próprio sistema mostra.
@pragma('vm:entry-point')
Future<void> _pushEmSegundoPlano(RemoteMessage msg) async {}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseChavePublica);
  await repo.iniciar();
  await Seguranca.iniciar();

  // Firebase só para o push. Se ainda não estiver configurado, segue sem ele.
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseMessaging.onBackgroundMessage(_pushEmSegundoPlano);
    Notificacoes.pushAtivo = true;
  } catch (_) {
    Notificacoes.pushAtivo = false;
  }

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
      home: StreamBuilder<AuthState>(
        stream: Supabase.instance.client.auth.onAuthStateChange,
        builder: (context, _) {
          final logado = Supabase.instance.client.auth.currentUser != null;
          if (logado) Seguranca.lembrarEmail(Supabase.instance.client.auth.currentUser?.email);
          return logado ? const Bloqueio(child: Raiz()) : const LoginTela();
        },
      ),
    );
  }
}
