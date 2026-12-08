import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'repositorio.dart';

/// Fotos da carteirinha de papel.
/// 1) Na hora: salva uma cópia DENTRO do celular (aparece mesmo sem internet).
/// 2) Depois: envia para o servidor. Quando der certo, a cópia local some
///    e fica a versão da nuvem (que a família também vê).
class FotosCarteirinha {
  static Future<Directory> _pasta(String petId) async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/carteirinhas/$petId');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Fotos que ainda estão só no celular (esperando internet).
  static Future<List<File>> locais(String petId) async {
    final dir = await _pasta(petId);
    final arquivos = dir.listSync().whereType<File>().where((f) => f.path.endsWith('.jpg')).toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    return arquivos;
  }

  /// Guarda a foto no celular e tenta enviar. Devolve o erro, se houver.
  static Future<String?> guardar(String petId, File foto) async {
    final dir = await _pasta(petId);
    final copia = await foto.copy('${dir.path}/${DateTime.now().millisecondsSinceEpoch}.jpg');
    return _enviar(petId, copia);
  }

  /// Tenta enviar o que ficou pendente (chamado ao abrir a carteirinha).
  static Future<void> enviarPendentes(String petId) async {
    for (final f in await locais(petId)) {
      if (await _enviar(petId, f) != null) break;
    }
  }

  static Future<String?> _enviar(String petId, File f) async {
    try {
      await repo.adicionarFotoCarteirinha(petId, f);
      await f.delete();
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  static Future<void> apagarLocal(File f) async {
    if (await f.exists()) await f.delete();
  }
}
