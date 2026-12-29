import 'dart:io';

import 'package:in_app_update/in_app_update.dart';

/// Se tiver versão nova na Play Store, a própria Google mostra o aviso
/// "Atualização disponível" e baixa em segundo plano.
class Atualizacao {
  static bool _verificou = false;

  static Future<void> verificar() async {
    if (_verificou || !Platform.isAndroid) return;
    _verificou = true;
    try {
      final info = await InAppUpdate.checkForUpdate();
      if (info.updateAvailability != UpdateAvailability.updateAvailable) return;
      if (info.flexibleUpdateAllowed) {
        final r = await InAppUpdate.startFlexibleUpdate();
        if (r == AppUpdateResult.success) await InAppUpdate.completeFlexibleUpdate();
      } else if (info.immediateUpdateAllowed) {
        await InAppUpdate.performImmediateUpdate();
      }
    } catch (_) {
      // Sem Play Store, sem internet ou instalado fora da loja: ignora.
    }
  }
}
