import 'package:cloud_firestore/cloud_firestore.dart';

enum StatusVacina { emDia, proxima, atrasada, informar, opcional }

/// Uma dose de vacina (prevista ou já aplicada).
class Vacina {
  final String id;
  final String nome; // ex: "V10", "Antirrábica"
  final String dose; // ex: "1ª dose", "Reforço anual"
  final DateTime? dataPrevista; // null = tutor precisa informar / vet decide
  final DateTime? dataAplicada;
  final bool opcional; // vacinas não essenciais: o veterinário decide
  final String origem; // 'calendario' | 'ocr' | 'manual'

  Vacina({
    required this.id,
    required this.nome,
    required this.dose,
    this.dataPrevista,
    this.dataAplicada,
    this.opcional = false,
    this.origem = 'calendario',
  });

  StatusVacina status([DateTime? agora]) {
    final hoje = _dia(agora ?? DateTime.now());
    if (dataAplicada != null) return StatusVacina.emDia;
    if (opcional && dataPrevista == null) return StatusVacina.opcional;
    if (dataPrevista == null) return StatusVacina.informar;
    final prev = _dia(dataPrevista!);
    if (prev.isBefore(hoje)) return StatusVacina.atrasada;
    if (prev.difference(hoje).inDays <= 30) return StatusVacina.proxima;
    return StatusVacina.emDia;
  }

  static DateTime _dia(DateTime d) => DateTime(d.year, d.month, d.day);

  Map<String, dynamic> toMap() => {
        'nome': nome,
        'dose': dose,
        'dataPrevista':
            dataPrevista == null ? null : Timestamp.fromDate(dataPrevista!),
        'dataAplicada':
            dataAplicada == null ? null : Timestamp.fromDate(dataAplicada!),
        'opcional': opcional,
        'origem': origem,
      };

  factory Vacina.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final m = doc.data() ?? {};
    return Vacina(
      id: doc.id,
      nome: m['nome'] ?? '',
      dose: m['dose'] ?? '',
      dataPrevista: (m['dataPrevista'] as Timestamp?)?.toDate(),
      dataAplicada: (m['dataAplicada'] as Timestamp?)?.toDate(),
      opcional: m['opcional'] ?? false,
      origem: m['origem'] ?? 'calendario',
    );
  }
}
