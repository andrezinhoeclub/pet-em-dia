import 'package:cloud_firestore/cloud_firestore.dart';

enum Especie { cachorro, gato }

class MembroFamilia {
  final String uid;
  final String nome;
  final int ordem; // 1 = recebe primeiro, 2 = depois, 3 = avó...

  MembroFamilia({required this.uid, required this.nome, required this.ordem});

  Map<String, dynamic> toMap() => {'uid': uid, 'nome': nome, 'ordem': ordem};

  factory MembroFamilia.fromMap(Map<String, dynamic> m) => MembroFamilia(
        uid: m['uid'] ?? '',
        nome: m['nome'] ?? '',
        ordem: (m['ordem'] ?? 99) as int,
      );
}

class Pet {
  final String id;
  final String donoUid;
  final List<String> membros; // uids com acesso (dono + família)
  final List<MembroFamilia> familia; // ordem da cascata de avisos
  final String nome;
  final Especie especie;
  final String raca;
  final DateTime nascimento;
  final double pesoKg;
  final String sexo; // 'macho' | 'femea'
  final bool castrado;
  final String? fotoUrl;
  final String? qrId;

  Pet({
    required this.id,
    required this.donoUid,
    required this.membros,
    required this.familia,
    required this.nome,
    required this.especie,
    required this.raca,
    required this.nascimento,
    required this.pesoKg,
    required this.sexo,
    required this.castrado,
    this.fotoUrl,
    this.qrId,
  });

  bool get ehCachorro => especie == Especie.cachorro;

  /// Idade escrita do jeito que as pessoas falam: "3 anos", "5 meses", "20 dias".
  String get idadeTexto {
    final hoje = DateTime.now();
    final dias = hoje.difference(nascimento).inDays;
    if (dias < 60) return '$dias dias';
    var meses = (hoje.year - nascimento.year) * 12 + hoje.month - nascimento.month;
    if (hoje.day < nascimento.day) meses--;
    if (meses < 12) return '$meses meses';
    final anos = meses ~/ 12;
    return anos == 1 ? '1 ano' : '$anos anos';
  }

  Map<String, dynamic> toMap() => {
        'donoUid': donoUid,
        'membros': membros,
        'familia': familia.map((f) => f.toMap()).toList(),
        'nome': nome,
        'especie': especie.name,
        'raca': raca,
        'nascimento': Timestamp.fromDate(nascimento),
        'pesoKg': pesoKg,
        'sexo': sexo,
        'castrado': castrado,
        'fotoUrl': fotoUrl,
        'qrId': qrId,
        'atualizadoEm': FieldValue.serverTimestamp(),
      };

  factory Pet.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Pet(
      id: doc.id,
      donoUid: m['donoUid'] ?? '',
      membros: List<String>.from(m['membros'] ?? const []),
      familia: (m['familia'] as List? ?? [])
          .map((e) => MembroFamilia.fromMap(Map<String, dynamic>.from(e)))
          .toList()
        ..sort((a, b) => a.ordem.compareTo(b.ordem)),
      nome: m['nome'] ?? '',
      especie: m['especie'] == 'gato' ? Especie.gato : Especie.cachorro,
      raca: m['raca'] ?? 'SRD (vira-lata)',
      nascimento: (m['nascimento'] as Timestamp?)?.toDate() ?? DateTime.now(),
      pesoKg: (m['pesoKg'] ?? 0).toDouble(),
      sexo: m['sexo'] ?? 'macho',
      castrado: m['castrado'] ?? false,
      fotoUrl: m['fotoUrl'],
      qrId: m['qrId'],
    );
  }
}
