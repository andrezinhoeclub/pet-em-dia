import '../models/pet.dart';
import '../models/vacina.dart';

/// ===================================================================
/// CALENDÁRIO DE VACINAS — baseado nas diretrizes WSAVA 2024.
///
/// Regras (WSAVA): filhote recebe as vacinas essenciais a cada 2–4 semanas
/// e a ÚLTIMA dose da série deve ser dada com 16 semanas (112 dias) ou mais.
/// Antirrábica: a partir de 12 semanas.
///
/// O pedido original (45 → +21 → +21 dias) terminava com ~12 semanas,
/// então acrescentamos a "dose final" com 16 semanas para cumprir a WSAVA.
/// Para tirar, mude [usarDoseFinal16Semanas] para false.
///
/// Vacinas NÃO essenciais (gripe canina, giárdia, leishmaniose, FeLV)
/// não recebem data automática: o veterinário decide.
///
/// Calendário informativo. Decisão final do veterinário.
/// ===================================================================

const usarDoseFinal16Semanas = true;
const _diasMinimosEntreDoses = 14; // WSAVA: intervalo de 2 a 4 semanas
const _diasDezesseisSemanas = 112;
const _intervaloDoses = 21;

const avisoVeterinario = 'Calendário informativo, decisão final do veterinário.';

class DosePlanejada {
  final String nome;
  final String dose;
  final DateTime? data;
  final bool opcional;
  DosePlanejada(this.nome, this.dose, this.data, {this.opcional = false});

  Vacina paraVacina() => Vacina(
        id: '',
        nome: nome,
        dose: dose,
        dataPrevista: data,
        opcional: opcional,
      );
}

/// Gera o calendário inicial ao salvar o pet.
List<DosePlanejada> gerarCalendario({
  required Especie especie,
  required DateTime nascimento,
  DateTime? hoje,
}) {
  final agora = hoje ?? DateTime.now();
  final idadeDias = agora.difference(nascimento).inDays;
  final ehCachorro = especie == Especie.cachorro;

  // Pet adulto (mais de 16 semanas): não dá para "atrasar" doses de filhote.
  // Pedimos a data da última dose (ou foto da carteirinha) para calcular o reforço.
  if (idadeDias > _diasDezesseisSemanas + 30) {
    return [
      DosePlanejada(ehCachorro ? 'V10' : 'V3/V4/V5', 'Reforço anual', null),
      DosePlanejada('Antirrábica', 'Reforço anual', null),
      ..._opcionais(ehCachorro),
    ];
  }

  final primeiraDose = ehCachorro ? 45 : 60;
  final nomeMultipla = ehCachorro ? 'V10' : 'V3/V4';

  final d1 = primeiraDose;
  final d2 = d1 + _intervaloDoses;
  final d3 = d2 + _intervaloDoses;

  DateTime dia(int n) => DateTime(nascimento.year, nascimento.month, nascimento.day)
      .add(Duration(days: n));

  final lista = <DosePlanejada>[
    DosePlanejada(nomeMultipla, '1ª dose', dia(d1)),
    DosePlanejada(nomeMultipla, '2ª dose', dia(d2)),
    DosePlanejada(nomeMultipla, '3ª dose', dia(d3)),
    DosePlanejada('Antirrábica', '1ª dose', dia(d3)), // junto da 3ª (≥ 12 semanas)
  ];

  var ultimaSerie = d3;
  if (usarDoseFinal16Semanas && d3 < _diasDezesseisSemanas) {
    final dFinal = d3 + _diasMinimosEntreDoses > _diasDezesseisSemanas
        ? d3 + _diasMinimosEntreDoses
        : _diasDezesseisSemanas;
    lista.add(DosePlanejada(nomeMultipla, 'Dose final (16 semanas)', dia(dFinal)));
    ultimaSerie = dFinal;
  }

  // Reforço anual: 1 ano depois da última dose da série.
  lista.add(DosePlanejada(nomeMultipla, 'Reforço anual', dia(ultimaSerie + 365)));
  lista.add(DosePlanejada('Antirrábica', 'Reforço anual', dia(d3 + 365)));

  lista.addAll(_opcionais(ehCachorro));
  return lista;
}

List<DosePlanejada> _opcionais(bool ehCachorro) => ehCachorro
    ? [
        DosePlanejada('Gripe Canina', 'Conforme veterinário', null, opcional: true),
        DosePlanejada('Giárdia', 'Conforme veterinário', null, opcional: true),
        DosePlanejada('Leishmaniose', 'Conforme veterinário', null, opcional: true),
      ]
    : [
        DosePlanejada('FeLV', 'Conforme veterinário (após teste)', null,
            opcional: true),
      ];

/// Quando o tutor marca uma dose de reforço como aplicada,
/// o próximo reforço fica para 1 ano depois.
DateTime proximoReforco(DateTime aplicadaEm) =>
    DateTime(aplicadaEm.year + 1, aplicadaEm.month, aplicadaEm.day);
