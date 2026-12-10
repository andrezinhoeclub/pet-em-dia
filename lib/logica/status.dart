import '../models/lembrete.dart';
import '../models/vacina.dart';
import '../widgets/comuns.dart';

/// Um item de status para a tela Hoje.
class ItemStatus {
  final NivelStatus nivel;
  final String texto;
  final int aba; // para onde levar ao tocar (2 = carteirinha, 3 = lembretes)
  final bool fazHoje; // entra no "O que falta hoje?"
  final Lembrete? lembrete; // dá para marcar "Já cuidei" direto da tela Hoje
  ItemStatus(this.nivel, this.texto, this.aba, {this.fazHoje = false, this.lembrete});
}

int _diasAte(DateTime d) {
  final h = DateTime.now();
  final hoje = DateTime(h.year, h.month, h.day);
  return DateTime(d.year, d.month, d.day).difference(hoje).inDays;
}

String _emDias(int n) => n == 0
    ? 'hoje'
    : n == 1
        ? 'amanhã'
        : 'em $n dias';

/// Junta vacinas e lembretes e devolve a lista ordenada: vermelho, amarelo, verde.
List<ItemStatus> calcularStatus(List<Vacina> vacinas, List<Lembrete> lembretes) {
  final itens = <ItemStatus>[];

  // ---- Vacinas ----
  final atrasadas = vacinas.where((v) => v.status() == StatusVacina.atrasada).toList();
  final proximas = vacinas.where((v) => v.status() == StatusVacina.proxima).toList()
    ..sort((a, b) => a.dataPrevista!.compareTo(b.dataPrevista!));
  final informar = vacinas.where((v) => v.status() == StatusVacina.informar);

  if (atrasadas.isNotEmpty) {
    itens.add(ItemStatus(NivelStatus.alerta,
        'Vacina ${atrasadas.first.nome} atrasada', 2, fazHoje: true));
  } else if (proximas.isNotEmpty) {
    final n = _diasAte(proximas.first.dataPrevista!);
    itens.add(ItemStatus(NivelStatus.aviso, 'Vacina ${proximas.first.nome} ${_emDias(n)}', 2,
        fazHoje: n == 0));
  } else if (informar.isNotEmpty) {
    itens.add(ItemStatus(NivelStatus.aviso, 'Informe a data da última vacina', 2));
  } else {
    itens.add(ItemStatus(NivelStatus.ok, 'Vacina em dia', 2));
  }

  // ---- Lembretes ----
  final agora = DateTime.now();
  for (final l in lembretes) {
    final nome = l.tipo == TipoLembrete.outro ? l.titulo : l.tipo.rotulo;
    switch (l.tipo) {
      case TipoLembrete.remedio:
        if (l.horario == null || l.jaDeuHoje) {
          itens.add(ItemStatus(NivelStatus.ok, '$nome de hoje já foi dado', 3));
          break;
        }
        final p = l.horario!.split(':');
        final hora = DateTime(agora.year, agora.month, agora.day, int.parse(p[0]),
            int.parse(p.length > 1 ? p[1] : '0'));
        itens.add(agora.isAfter(hora)
            ? ItemStatus(NivelStatus.alerta, '$nome das ${l.horario} não foi dado', 3,
                fazHoje: true, lembrete: l)
            : ItemStatus(NivelStatus.aviso, '$nome às ${l.horario}', 3, fazHoje: true, lembrete: l));
      case TipoLembrete.racao:
        final d = l.diasDeRacao;
        if (d == null) break;
        if (d <= 0) {
          itens.add(ItemStatus(NivelStatus.alerta, 'Ração acabou', 3, fazHoje: true));
        } else if (d <= 4) {
          itens.add(ItemStatus(NivelStatus.aviso, 'Ração acaba em $d dias', 3, fazHoje: true));
        } else {
          itens.add(ItemStatus(NivelStatus.ok, 'Ração para $d dias', 3));
        }
      default:
        if (l.proximaData == null) break;
        final n = _diasAte(l.proximaData!);
        if (n < 0) {
          itens.add(ItemStatus(NivelStatus.alerta, '$nome atrasado', 3, fazHoje: true, lembrete: l));
        } else if (n <= 7) {
          itens.add(ItemStatus(NivelStatus.aviso, '$nome vence ${_emDias(n)}', 3,
              fazHoje: n == 0, lembrete: n == 0 ? l : null));
        } else {
          itens.add(ItemStatus(NivelStatus.ok, '$nome em dia', 3));
        }
    }
  }

  itens.sort((a, b) => b.nivel.index.compareTo(a.nivel.index));
  return itens;
}
