import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Acesso ao servidor para os "cuidados extras": emergência, peso, sintomas,
/// estoque e pet perdido. Tudo online (precisa de internet).
class Cuidados {
  static SupabaseClient get _sb => Supabase.instance.client;

  // ---------- Emergência ----------
  static Future<Map<String, dynamic>> emergencia(String petId) async {
    final r = await _sb.from('pets').select('emergencia').eq('id', petId).single();
    return Map<String, dynamic>.from((r['emergencia'] as Map?) ?? {});
  }

  static Future<void> salvarEmergencia(String petId, Map<String, dynamic> dados) =>
      _sb.from('pets').update({'emergencia': dados}).eq('id', petId);

  // ---------- Peso ----------
  static Future<List<Map<String, dynamic>>> pesos(String petId) async =>
      List<Map<String, dynamic>>.from(
          await _sb.from('pet_pesos').select().eq('pet_id', petId).order('data').limit(200));

  static Future<void> registrarPeso(String petId, double kg) async {
    await _sb.from('pet_pesos').insert({'pet_id': petId, 'kg': kg});
    await _sb.from('pets').update({'peso_kg': kg}).eq('id', petId);
  }

  static Future<void> apagarPeso(int id) => _sb.from('pet_pesos').delete().eq('id', id);

  // ---------- Sintomas ----------
  static Future<List<Map<String, dynamic>>> sintomas(String petId, {int dias = 60}) async =>
      List<Map<String, dynamic>>.from(await _sb
          .from('pet_sintomas')
          .select()
          .eq('pet_id', petId)
          .gte('criado_em', DateTime.now().subtract(Duration(days: dias)).toUtc().toIso8601String())
          .order('criado_em', ascending: false));

  static Future<void> anotarSintoma(
      String petId, String texto, List<String> etiquetas, List<File> fotos) async {
    final urls = <String>[];
    for (final f in fotos) {
      final caminho = '$petId/sintoma-${DateTime.now().microsecondsSinceEpoch}.jpg';
      await _sb.storage
          .from('pets')
          .upload(caminho, f, fileOptions: const FileOptions(contentType: 'image/jpeg'));
      urls.add(_sb.storage.from('pets').getPublicUrl(caminho));
    }
    await _sb.from('pet_sintomas').insert(
        {'pet_id': petId, 'texto': texto, 'etiquetas': etiquetas, 'fotos': urls});
  }

  static Future<void> apagarSintoma(int id) => _sb.from('pet_sintomas').delete().eq('id', id);

  // ---------- Estoque ----------
  static Future<List<Map<String, dynamic>>> estoque(String petId) async =>
      List<Map<String, dynamic>>.from(
          await _sb.from('pet_estoque').select().eq('pet_id', petId).order('criado_em'));

  static Future<void> salvarItem(String petId, Map<String, dynamic> item) {
    final dados = {...item, 'pet_id': petId}..remove('id');
    return item['id'] == null
        ? _sb.from('pet_estoque').insert(dados)
        : _sb.from('pet_estoque').update(dados).eq('id', item['id']);
  }

  static Future<void> apagarItem(int id) => _sb.from('pet_estoque').delete().eq('id', id);

  // ---------- Pet perdido ----------
  static Future<Map<String, dynamic>?> perdidoAtivo(String petId) async {
    final r = await _sb
        .from('pet_perdido')
        .select()
        .eq('pet_id', petId)
        .isFilter('encontrado_em', null)
        .order('criado_em', ascending: false)
        .limit(1);
    return (r as List).isEmpty ? null : Map<String, dynamic>.from(r.first);
  }

  static Future<void> avisarPerdido(
      String petId, double lat, double lng, String local, String descricao) async {
    await _sb.rpc('avisar_perdido', params: {
      'p_pet': petId,
      'p_lat': lat,
      'p_lng': lng,
      'p_local': local,
      'p_descricao': descricao,
    });
    // Manda já (sem esperar o robô de 10 em 10 minutos).
    try {
      await _sb.functions.invoke('avisar-promocao');
    } catch (_) {}
  }

  static Future<void> encontrado(String petId) => _sb.rpc('pet_encontrado', params: {'p_pet': petId});
}
