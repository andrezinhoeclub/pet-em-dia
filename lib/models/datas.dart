/// Conversão de datas entre o app e o banco (Supabase usa texto ISO).

/// "2026-03-10" → DateTime (sem horário).
DateTime? lerData(dynamic v) {
  if (v == null) return null;
  final d = DateTime.tryParse(v.toString());
  if (d == null) return null;
  return v.toString().length <= 10 ? DateTime(d.year, d.month, d.day) : d.toLocal();
}

/// DateTime → "2026-03-10".
String? gravarData(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// DateTime → data e hora completas (para "Já dei").
String? gravarDataHora(DateTime? d) => d?.toUtc().toIso8601String();
