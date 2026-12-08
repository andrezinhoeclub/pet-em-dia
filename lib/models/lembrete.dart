import 'datas.dart';

enum TipoLembrete { remedio, vermifugo, antipulgas, racao, banho, vacina, outro }

extension TipoLembreteTexto on TipoLembrete {
  String get emoji => switch (this) {
        TipoLembrete.remedio => '💊',
        TipoLembrete.vermifugo => '🪱',
        TipoLembrete.antipulgas => '🐜',
        TipoLembrete.racao => '🥣',
        TipoLembrete.banho => '🛁',
        TipoLembrete.vacina => '💉',
        TipoLembrete.outro => '⏰',
      };

  String get rotulo => switch (this) {
        TipoLembrete.remedio => 'Remédio',
        TipoLembrete.vermifugo => 'Vermífugo',
        TipoLembrete.antipulgas => 'Antipulgas',
        TipoLembrete.racao => 'Ração',
        TipoLembrete.banho => 'Banho',
        TipoLembrete.vacina => 'Vacina',
        TipoLembrete.outro => 'Lembrete',
      };
}

/// Lembrete do pet.
/// - Remédio: tem horário diário (ex: "08:00") e usa o "Já dei".
/// - Vermífugo/antipulgas/banho: tem próxima data e intervalo em dias.
/// - Ração: controla estoque (kg no pacote + gramas por dia).
class Lembrete {
  final String id;
  final TipoLembrete tipo;
  final String titulo;
  final String? horario; // "08:00" (remédio)
  final DateTime? proximaData; // vermífugo, antipulgas, banho
  final int? intervaloDias; // ex: 90 (vermífugo), 30 (antipulgas), 15 (banho)
  final double? pacoteKg; // ração
  final int? gramasPorDia; // ração
  final DateTime? inicioPacote; // ração: quando abriu o pacote
  final DateTime? ultimaConfirmacao; // último "Já dei"
  final String? ultimaConfirmacaoPor;

  Lembrete({
    required this.id,
    required this.tipo,
    required this.titulo,
    this.horario,
    this.proximaData,
    this.intervaloDias,
    this.pacoteKg,
    this.gramasPorDia,
    this.inicioPacote,
    this.ultimaConfirmacao,
    this.ultimaConfirmacaoPor,
  });

  /// Ração: quantos dias ainda faltam até acabar.
  int? get diasDeRacao {
    if (pacoteKg == null || gramasPorDia == null || inicioPacote == null) {
      return null;
    }
    if (gramasPorDia! <= 0) return null;
    final duracao = (pacoteKg! * 1000 / gramasPorDia!).floor();
    final usados = DateTime.now().difference(inicioPacote!).inDays;
    return (duracao - usados).clamp(0, duracao);
  }

  /// Ração: fração que ainda resta (0.0 a 1.0) para a barra de progresso.
  double? get fracaoRacao {
    if (pacoteKg == null || gramasPorDia == null || gramasPorDia! <= 0) {
      return null;
    }
    final duracao = pacoteKg! * 1000 / gramasPorDia!;
    final restam = diasDeRacao ?? 0;
    return (restam / duracao).clamp(0.0, 1.0);
  }

  /// Remédio: já deram hoje?
  bool get jaDeuHoje {
    if (ultimaConfirmacao == null) return false;
    final h = DateTime.now();
    final u = ultimaConfirmacao!;
    return u.year == h.year && u.month == h.month && u.day == h.day;
  }

  Map<String, dynamic> toMap(String petId) => {
        'id': id,
        'pet_id': petId,
        'tipo': tipo.name,
        'titulo': titulo,
        'horario': horario,
        'proxima_data': gravarData(proximaData),
        'intervalo_dias': intervaloDias,
        'pacote_kg': pacoteKg,
        'gramas_por_dia': gramasPorDia,
        'inicio_pacote': gravarData(inicioPacote),
        'ultima_confirmacao': gravarDataHora(ultimaConfirmacao),
        'ultima_confirmacao_por': ultimaConfirmacaoPor,
      };

  factory Lembrete.fromMap(Map<String, dynamic> m) => Lembrete(
        id: m['id'] ?? '',
        tipo: TipoLembrete.values.firstWhere((t) => t.name == m['tipo'],
            orElse: () => TipoLembrete.outro),
        titulo: m['titulo'] ?? '',
        horario: m['horario'],
        proximaData: lerData(m['proxima_data']),
        intervaloDias: (m['intervalo_dias'] as num?)?.toInt(),
        pacoteKg: (m['pacote_kg'] as num?)?.toDouble(),
        gramasPorDia: (m['gramas_por_dia'] as num?)?.toInt(),
        inicioPacote: lerData(m['inicio_pacote']),
        ultimaConfirmacao: lerData(m['ultima_confirmacao']),
        ultimaConfirmacaoPor: m['ultima_confirmacao_por'],
      );
}
