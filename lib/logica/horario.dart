/// Aberto agora? A partir do horário que o parceiro cadastrou.
/// horarios = {"0": null, "1": ["08:00","19:00"], ...} (0 = domingo).
class SituacaoLoja {
  final bool? aberto; // null = loja não informou horário
  final String texto;
  const SituacaoLoja(this.aberto, this.texto);
}

const _dias = ['dom', 'seg', 'ter', 'qua', 'qui', 'sex', 'sáb'];

int? _min(String? hhmm) {
  final p = (hhmm ?? '').split(':');
  if (p.length != 2) return null;
  final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
  return h == null || m == null ? null : h * 60 + m;
}

String _hora(String hhmm) {
  final p = hhmm.split(':');
  final h = int.parse(p[0]);
  return p[1] == '00' ? '${h}h' : '${h}h${p[1]}';
}

List<String>? _faixa(Map h, int dia) {
  final v = h['$dia'];
  if (v is List && v.length == 2 && _min('${v[0]}') != null && _min('${v[1]}') != null) {
    return ['${v[0]}', '${v[1]}'];
  }
  return null;
}

SituacaoLoja situacaoLoja(Map<String, dynamic> p, [DateTime? agora]) {
  if (p['atende_24h'] == true) return const SituacaoLoja(true, '🟢 Aberto 24h');
  final h = p['horarios'];
  if (h is! Map || h.isEmpty) return const SituacaoLoja(null, '');
  final t = agora ?? DateTime.now();
  final hoje = t.weekday % 7;
  final agoraMin = t.hour * 60 + t.minute;

  // Ontem passando da meia-noite (ex.: 18:00 às 02:00)?
  final ontem = _faixa(h, (hoje + 6) % 7);
  if (ontem != null) {
    final a = _min(ontem[0])!, f = _min(ontem[1])!;
    if (f <= a && agoraMin < f) return SituacaoLoja(true, '🟢 Aberto · fecha às ${_hora(ontem[1])}');
  }
  final f0 = _faixa(h, hoje);
  if (f0 != null) {
    final a = _min(f0[0])!, f = _min(f0[1])!;
    final aberto = f > a ? (agoraMin >= a && agoraMin < f) : agoraMin >= a;
    if (aberto) return SituacaoLoja(true, '🟢 Aberto · fecha às ${_hora(f0[1])}');
    if (agoraMin < a) return SituacaoLoja(false, '🔴 Fechado · abre hoje às ${_hora(f0[0])}');
  }
  for (var i = 1; i <= 7; i++) {
    final d = (hoje + i) % 7;
    final f = _faixa(h, d);
    if (f != null) {
      final quando = i == 1 ? 'amanhã' : _dias[d];
      return SituacaoLoja(false, '🔴 Fechado · abre $quando às ${_hora(f[0])}');
    }
  }
  return const SituacaoLoja(false, '🔴 Fechado');
}
