import 'datas.dart';

enum Especie { cachorro, gato }

class MembroFamilia {
  final String uid;
  final String nome;
  final int ordem; // 1 = recebe primeiro, 2 = depois, 3 = avó...

  MembroFamilia({required this.uid, required this.nome, required this.ordem});

  factory MembroFamilia.fromMap(Map<String, dynamic> m) => MembroFamilia(
        uid: m['user_id'] ?? '',
        nome: m['nome'] ?? '',
        ordem: (m['ordem'] as num?)?.toInt() ?? 99,
      );
}

class Pet {
  final String id;
  final String donoUid;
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
  final String status; // 'ativo' | 'faleceu' | 'doado'
  final List<String> carteirinhaFotos; // fotos da carteirinha de papel
  final List<String> carteirinhaLinks; // carteirinha online (site da clínica)
  final bool idadeAproximada; // não sabe a data exata
  final String? porte; // mini | pequeno | medio | grande | gigante
  final String? microchip; // tem | nao | nao_sei
  final String? microchipNum;
  final String saude; // saudavel | tratamento

  // ---- Português certinho: "o Thor" / "a Mel" (usa o sexo cadastrado) ----
  bool get femea => sexo == 'femea';
  /// Escolhe a palavra conforme o sexo: pet.g('salvo', 'salva').
  String g(String macho, String femea) => this.femea ? femea : macho;
  String get oNome => '${g('o', 'a')} $nome'; // o Thor / a Mel
  String get ONome => '${g('O', 'A')} $nome'; // O Thor / A Mel
  String get doNome => '${g('do', 'da')} $nome'; // do Thor / da Mel
  String get peloNome => '${g('pelo', 'pela')} $nome';
  String get ele => g('ele', 'ela');
  String get dele => g('dele', 'dela');

  Pet({
    required this.id,
    required this.donoUid,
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
    this.status = 'ativo',
    this.carteirinhaFotos = const [],
    this.carteirinhaLinks = const [],
    this.idadeAproximada = false,
    this.porte,
    this.microchip,
    this.microchipNum,
    this.saude = 'saudavel',
  });

  static const portes = {'mini': 'Mini', 'pequeno': 'Pequeno', 'medio': 'Médio', 'grande': 'Grande', 'gigante': 'Gigante'};
  bool get emTratamento => saude == 'tratamento';

  bool get ehCachorro => especie == Especie.cachorro;
  bool get ativo => status == 'ativo';
  List<String> get membros => familia.map((f) => f.uid).toList();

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

  int get idadeMeses {
    final hoje = DateTime.now();
    var meses = (hoje.year - nascimento.year) * 12 + hoje.month - nascimento.month;
    if (hoje.day < nascimento.day) meses--;
    return meses < 0 ? 0 : meses;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'dono_id': donoUid,
        'nome': nome,
        'especie': especie.name,
        'raca': raca,
        'nascimento': gravarData(nascimento),
        'peso_kg': pesoKg,
        'sexo': sexo,
        'castrado': castrado,
        'foto_url': fotoUrl,
        if (qrId != null) 'qr_id': qrId,
      };

  factory Pet.fromMap(Map<String, dynamic> m, [List<MembroFamilia> familia = const []]) {
    final fam = [...familia]..sort((a, b) => a.ordem.compareTo(b.ordem));
    return Pet(
      id: m['id'] ?? '',
      donoUid: m['dono_id'] ?? '',
      familia: fam,
      nome: m['nome'] ?? '',
      especie: m['especie'] == 'gato' ? Especie.gato : Especie.cachorro,
      raca: m['raca'] ?? 'SRD (vira-lata)',
      nascimento: lerData(m['nascimento']) ?? DateTime.now(),
      pesoKg: (m['peso_kg'] as num?)?.toDouble() ?? 0,
      sexo: m['sexo'] ?? 'macho',
      castrado: m['castrado'] ?? false,
      fotoUrl: m['foto_url'],
      qrId: m['qr_id'],
      status: m['status'] ?? 'ativo',
      carteirinhaFotos: List<String>.from(m['carteirinha_fotos'] ?? const []),
      carteirinhaLinks: List<String>.from(m['carteirinha_links'] ?? const []),
      idadeAproximada: m['idade_aproximada'] ?? false,
      porte: m['porte'],
      microchip: m['microchip'],
      microchipNum: m['microchip_num'],
      saude: m['saude'] ?? 'saudavel',
    );
  }
}
