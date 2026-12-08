import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/vacina.dart';

/// Lê a foto da carteirinha de papel (no próprio celular, sem internet)
/// e tenta achar vacinas + datas. O tutor SEMPRE confere antes de salvar.
class OcrCarteirinha {
  static final _datas = RegExp(r'(\d{1,2})[\/\.\-](\d{1,2})[\/\.\-](\d{2,4})');

  // Palavra encontrada na carteirinha → nome que fica no app.
  // Inclui os nomes comerciais que vêm no adesivo da vacina.
  static final _vacinas = <RegExp, String>{
    RegExp(r'\bV\s?10\b|d[eé]ctupla|vanguard|recombitek|duramune|nobivac\s*dhp|canigen|dhpp',
        caseSensitive: false): 'V10',
    RegExp(r'\bV\s?8\b|[oó]ctupla', caseSensitive: false): 'V8',
    RegExp(r'\bV\s?5\b|qu[ií]ntupla', caseSensitive: false): 'V5',
    RegExp(r'\bV\s?4\b|qu[aá]drupla|felocell|purevax|fel-?o-?vax', caseSensitive: false): 'V4',
    RegExp(r'\bV\s?3\b|tr[ií]plice', caseSensitive: false): 'V3',
    RegExp(r'raiva|r[aá]bica|antirr|rabisin|defensor|rai-?vac|rabvac|imrab',
        caseSensitive: false): 'Antirrábica',
    RegExp(r'gripe|tosse|bordetel|bronchi|pneumodog|kc\b', caseSensitive: false): 'Gripe Canina',
    RegExp(r'gi[aá]rd', caseSensitive: false): 'Giárdia',
    RegExp(r'leish', caseSensitive: false): 'Leishmaniose',
    RegExp(r'felv|leucemia|leucogen', caseSensitive: false): 'FeLV',
  };

  /// Resultado da leitura: vacinas reconhecidas + datas soltas
  /// (datas que apareceram sem o nome da vacina perto).
  static List<DateTime> datasSoltas = [];

  static Future<List<Vacina>> ler(File foto) async {
    final leitor = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final resultado = await leitor.processImage(InputImage.fromFile(foto));
      final linhas = <String>[
        for (final b in resultado.blocks)
          for (final l in b.lines) l.text,
      ];
      final achadas = _interpretar(linhas);
      final usadas = achadas.map((v) => v.dataAplicada).toSet();
      datasSoltas = {
        for (final l in linhas)
          for (final m in _datas.allMatches(l))
            if (_paraData(m) case final d?) d
      }.where((d) => !usadas.contains(d)).toList()
        ..sort();
      return achadas;
    } finally {
      await leitor.close();
    }
  }

  static List<Vacina> _interpretar(List<String> linhas) {
    final achadas = <Vacina>[];
    final vistos = <String>{};
    for (var i = 0; i < linhas.length; i++) {
      final linha = linhas[i];
      for (final entrada in _vacinas.entries) {
        if (!entrada.key.hasMatch(linha)) continue;
        // Data na mesma linha ou na de baixo.
        final data = _primeiraData(linha) ??
            (i + 1 < linhas.length ? _primeiraData(linhas[i + 1]) : null);
        if (data == null) continue;
        final chave = '${entrada.value}-${data.toIso8601String()}';
        if (vistos.add(chave)) {
          achadas.add(Vacina(
            id: '',
            nome: entrada.value,
            dose: 'Dose registrada',
            dataAplicada: data,
            origem: 'ocr',
          ));
        }
        break;
      }
    }
    achadas.sort((a, b) => a.dataAplicada!.compareTo(b.dataAplicada!));
    return achadas;
  }

  static DateTime? _primeiraData(String s) {
    final m = _datas.firstMatch(s);
    if (m == null) return null;
    return _paraData(m);
  }

  static DateTime? _paraData(RegExpMatch m) {
    final d = int.tryParse(m.group(1)!);
    final mes = int.tryParse(m.group(2)!);
    var a = int.tryParse(m.group(3)!);
    if (d == null || mes == null || a == null) return null;
    if (a < 100) a += 2000;
    if (mes < 1 || mes > 12 || d < 1 || d > 31) return null;
    final data = DateTime(a, mes, d);
    if (data.isAfter(DateTime.now().add(const Duration(days: 1)))) {
      // Provavelmente é a data do PRÓXIMO reforço escrita pelo vet: ignora.
      return null;
    }
    return data;
  }
}
