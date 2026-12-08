// ARQUIVO PROVISÓRIO.
// O Firebase aqui serve SÓ para entregar notificações push (plano grátis
// Spark, sem cartão). Quando você rodar "flutterfire configure", este
// arquivo é substituído pelo verdadeiro. Até lá, o app funciona normalmente,
// só sem o push entre celulares da família (os alarmes do celular funcionam).
import 'package:firebase_core/firebase_core.dart';

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => const FirebaseOptions(
        apiKey: '',
        appId: '',
        messagingSenderId: '',
        projectId: '',
      );
}
