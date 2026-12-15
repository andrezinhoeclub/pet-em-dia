import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../logica/horario.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import 'indicar_lugar_tela.dart';
import '../widgets/comuns.dart';

/// TELA 7 — Descontos perto de você (petshops parceiros).
///
/// Cada parceiro no Supabase (tabela "parceiros", ofertas em JSON):
/// { nome, endereco, lat, lng, ativo: true,
///   ofertas: [ { id, titulo, precoDe, precoPor, descontoPct, categoria } ] }
class DescontosTela extends StatefulWidget {
  final String? filtro; // ex: 'ração' quando vem do botão "Pedir agora"
  final String tipoInicial; // 'petshop' | 'veterinario' | 'hotel'
  const DescontosTela({super.key, this.filtro, this.tipoInicial = 'petshop'});
  @override
  State<DescontosTela> createState() => _DescontosTelaState();
}

class _DescontosTelaState extends State<DescontosTela> {
  // Centro de Pinhais (usado enquanto não temos a localização).
  static const _pinhais = LatLng(-25.4447, -49.1925);
  LatLng? _eu;
  String? _pegando;
  late String _tipo = widget.tipoInicial; // 'petshop' | 'veterinario' | 'hotel'
  double? _raioKm = 15; // null = todos
  String _cidade = '';
  final _mapa = MapController();
  final _vistos = <String>{}; // parceiros já contados como visita nesta tela
  Map<String, Map<String, dynamic>> _meus = {}; // 'parceiro-oferta' -> cupom
  StreamSubscription? _subCupons;

  @override
  void initState() {
    super.initState();
    repo.recarregar('parceiros');
    _subCupons = repo.meusCupons().listen((l) {
      final m = <String, Map<String, dynamic>>{};
      for (final c in l) {
        final k = '${c['parceiro_id']}-${c['oferta_id']}';
        // Se tem um usado e um aberto, vale o usado.
        if (m[k] == null || c['usado'] == true) m[k] = c;
      }
      if (mounted) setState(() => _meus = m);
      if (m.values.any((c) => c['usado'] == true) && !repo.jaPediuAvaliacao) _pedirAvaliacao();
    });
    _localizar();
  }

  /// Depois do primeiro cupom usado: pede uma nota na Play Store (uma vez só).
  Future<void> _pedirAvaliacao() async {
    await repo.marcarPediuAvaliacao();
    if (!mounted) return;
    final avaliar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('🎉 Cupom usado!', textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: const [
          Text('Está gostando do Pet em Dia?',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          SizedBox(height: 8),
          Text('★★★★★', style: TextStyle(fontSize: 30, color: Color(0xFFFFC107), letterSpacing: 4)),
          SizedBox(height: 6),
          Text('Sua nota ajuda outros tutores a encontrar o app.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 15)),
        ]),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Agora não')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Avaliar na Play Store')),
        ],
      ),
    );
    if (avaliar == true) {
      final abriu = await launchUrl(Uri.parse('market://details?id=br.com.petemdia.pet_em_dia'),
          mode: LaunchMode.externalApplication).catchError((_) => false);
      if (!abriu) {
        await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=br.com.petemdia.pet_em_dia'),
            mode: LaunchMode.externalApplication);
      }
    }
  }

  Future<void> _localizar() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium));
      if (mounted) {
        setState(() => _eu = LatLng(pos.latitude, pos.longitude));
        repo.salvarLocal(pos.latitude, pos.longitude);
        try {
          _mapa.move(_eu!, 12);
        } catch (_) {}
      }
    } catch (_) {}
  }

  double? _km(Map<String, dynamic> p) {
    if (_eu == null || p['lat'] == null) return null;
    return Distance().as(LengthUnit.Meter, _eu!,
            LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble())) /
        1000;
  }

  Future<void> _pegarCupom(String parceiroId, Map oferta) async {
    final chave = '$parceiroId-${oferta['id']}';
    setState(() => _pegando = chave);
    try {
      final codigo = await repo.pegarCupom(parceiroId, '${oferta['id']}');
      if (!mounted) return;
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Seu cupom 🎉'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${oferta['titulo']}', textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: Border.all(color: Cores.laranja, width: 2),
                borderRadius: BorderRadius.circular(14),
              ),
              child: SelectableText(codigo,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w900, color: Cores.verde)),
            ),
            const SizedBox(height: 10),
            const Text('Mostre este código no caixa do petshop.',
                style: TextStyle(fontSize: 15)),
          ]),
          actions: [
            TextButton(
                onPressed: () => Clipboard.setData(ClipboardData(text: codigo)),
                child: const Text('Copiar')),
            FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Ok')),
          ],
        ),
      );
    } catch (e) {
      final msg = e.toString().contains('já usou') ? 'Você já usou esta promoção. 😉'
          : e.toString().contains('encerrada') ? 'Esta promoção acabou.'
          : 'Não deu para gerar o cupom. Verifique a internet.';
      if (mounted) avisar(context, msg, erro: true);
    } finally {
      if (mounted) setState(() => _pegando = null);
    }
  }

  @override
  void dispose() {
    _subCupons?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.filtro == null ? 'Parceiros' : 'Ofertas de ${widget.filtro}')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.parceiros(),
        builder: (context, snap) {
          var parceiros = (snap.data ?? [])
              .where((p) => (p['tipo'] ?? 'petshop') == (widget.filtro != null ? 'petshop' : _tipo))
              .toList();
          var semOferta = false;
          if (widget.filtro != null) {
            final alvo = _semAcento(widget.filtro!);
            final comOferta = parceiros.where((p) => (p['ofertas'] as List? ?? []).any((o) =>
                _semAcento('${o['categoria']} ${o['titulo']} ${o['descricao'] ?? ''}').contains(alvo))).toList();
            // Se nenhum tem oferta desse item, mostra todos os petshops mesmo assim.
            if (comOferta.isNotEmpty) {
              parceiros = comOferta;
            } else {
              semOferta = true;
            }
          }
          // Busca por cidade (ou bairro/endereço) tem prioridade sobre o raio.
          final busca = _cidade.trim().toLowerCase();
          if (busca.isNotEmpty) {
            parceiros = parceiros
                .where((p) => '${p['cidade'] ?? ''} ${p['endereco'] ?? ''} ${p['nome'] ?? ''}'
                    .toLowerCase()
                    .contains(busca))
                .toList();
          } else if (widget.filtro == null && _raioKm != null && _eu != null) {
            parceiros = parceiros.where((p) => (_km(p) ?? 0) <= _raioKm!).toList();
          }
          parceiros.sort((a, b) {
            final fa = situacaoLoja(a).aberto == false ? 1 : 0;
            final fb = situacaoLoja(b).aberto == false ? 1 : 0;
            if (fa != fb) return fa.compareTo(fb);
            return (_km(a) ?? 999).compareTo(_km(b) ?? 999);
          });

          return ListView(padding: const EdgeInsets.all(16), children: [
            if (widget.filtro == null) ...[
              const CartaoIndicar(compacto: true),
              Row(children: [
                _abaTipo('petshop', '🏪 Petshops'),
                const SizedBox(width: 8),
                _abaTipo('veterinario', '🩺 Vets'),
                const SizedBox(width: 8),
                _abaTipo('hotel', '🏨 Hotéis'),
              ]),
              const SizedBox(height: 12),
              TextField(
                style: const TextStyle(fontSize: 18),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search), hintText: 'Buscar por cidade ou bairro'),
                onChanged: (v) => setState(() => _cidade = v),
              ),
              const SizedBox(height: 10),
              if (_cidade.trim().isEmpty)
                Wrap(spacing: 8, children: [
                  for (final r in [5.0, 15.0, 30.0, null])
                    ChoiceChip(
                      label: Text(r == null ? 'Todos' : 'Até ${r.toInt()} km',
                          style: const TextStyle(fontSize: 16)),
                      selected: _raioKm == r,
                      selectedColor: const Color(0xFFFFE7D1),
                      onSelected: (_) => setState(() => _raioKm = r),
                    ),
                ]),
              if (_eu == null)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('📍 Ligue a localização do celular para ver os mais perto de você.',
                      style: TextStyle(fontSize: 14, color: Colors.black54)),
                ),
              const SizedBox(height: 12),
            ],
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  mapController: _mapa,
                  options: MapOptions(initialCenter: _eu ?? _pinhais, initialZoom: 12),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'br.com.petemdia.app',
                    ),
                    MarkerLayer(markers: [
                      if (_eu != null)
                        Marker(point: _eu!, child: const Icon(Icons.my_location, color: Colors.blue, size: 28)),
                      for (final p in parceiros)
                        if (p['lat'] != null)
                          Marker(
                            point: LatLng((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()),
                            width: 44,
                            height: 44,
                            child: const Icon(Icons.location_on, color: Cores.laranja, size: 42),
                          ),
                    ]),
                    const RichAttributionWidget(attributions: [
                      TextSourceAttribution('OpenStreetMap'),
                    ]),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (semOferta && parceiros.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text('Ainda sem promoção de ${widget.filtro} — veja os petshops parceiros:',
                    style: const TextStyle(fontSize: 16, color: Colors.black54)),
              ),
            if (snap.hasData && parceiros.isEmpty)
              Vazio(_tipo == 'veterinario' ? '🩺' : _tipo == 'hotel' ? '🏨' : '🏷️',
                  'Ainda não temos ${_tipo == 'veterinario' ? 'veterinários' : _tipo == 'hotel' ? 'hotéis para pets' : 'petshops'} parceiros por aqui.\nConhece um? Indique ali em cima! 🐾'),
            for (final p in parceiros) ...[
              _cardLocal(p),
              const SizedBox(height: 14),
            ],
          ]);
        },
      ),
    );
  }

  Widget _abaTipo(String tipo, String texto) => Expanded(
        child: GestureDetector(
          onTap: () => setState(() => _tipo = tipo),
          child: Container(
            height: 54,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _tipo == tipo ? const Color(0xFFFFF3E6) : Cores.branco,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: _tipo == tipo ? Cores.laranja : const Color(0xFFDDDDDD), width: 2),
            ),
            child: Text(texto,
                maxLines: 1,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _tipo == tipo ? const Color(0xFFB55400) : Colors.black87)),
          ),
        ),
      );

  /// Um cartão por lugar: nome em destaque e as promoções dele dentro.
  Widget _cardLocal(Map<String, dynamic> p) {
    final km = _km(p);
    final vet = (p['tipo'] ?? 'petshop') == 'veterinario';
    final icone = vet ? '🩺' : p['tipo'] == 'hotel' ? '🏨' : '🏪';
    if (p['id'] != null && _vistos.add(p['id'].toString())) repo.registrarEvento(p['id'].toString(), 'visita');
    final ofertas = (p['ofertas'] as List? ?? []).cast<Map>().toList()
      ..sort((a, b) => (_usado(p, a) ? 1 : 0).compareTo(_usado(p, b) ? 1 : 0));
    final zap = (p['whatsapp'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final temLocal = p['lat'] != null && p['lng'] != null;
    final sit = situacaoLoja(p);
    final fechado = sit.aberto == false;
    final emergencia = (p['emergencia'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
    final etiquetas = [
      if (p['atende_24h'] == true && sit.aberto == null) '🕒 24h',
      if (p['domiciliar'] == true) '🏠 Atende em casa',
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Opacity(
          opacity: fechado ? 0.45 : 1,
          child: _conteudoLocal(p, sit, km, vet, icone, ofertas, zap, temLocal, etiquetas),
        ),
        if (emergencia.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
            child: _botao('🚨 Emergência 24h · Ligar', const Color(0xFFD32F2F), Cores.branco, null, () {
              launchUrl(Uri.parse('tel:+$emergencia'));
            }),
          ),
      ]),
    );
  }

  Widget _conteudoLocal(Map<String, dynamic> p, SituacaoLoja sit, double? km, bool vet, String icone,
      List<Map> ofertas, String zap, bool temLocal, List<String> etiquetas) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: Cores.verde,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Text('$icone ${p['nome']}',
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w900, color: Cores.branco)),
              ),
              if (km != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 4),
                  child: Text('📍 ${km.toStringAsFixed(1).replaceAll('.', ',')} km',
                      style: const TextStyle(fontSize: 15, color: Cores.branco)),
                ),
            ]),
            if ((p['descricao'] ?? '').toString().isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('${p['descricao']}',
                    style: const TextStyle(fontSize: 15, color: Color(0xDDFFFFFF))),
              ),
            if (sit.texto.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: sit.aberto == true ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(8)),
                  child: Text(sit.texto,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: sit.aberto == true ? const Color(0xFF2E7D32) : const Color(0xFFC62828))),
                ),
              ),
            if (etiquetas.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final e in etiquetas)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(8)),
                      child: Text(e, style: const TextStyle(fontSize: 13, color: Cores.branco)),
                    ),
                ]),
              ),
          ]),
        ),
        if (ofertas.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text('Sem promoções no momento',
                style: TextStyle(fontSize: 15, color: Colors.black45)),
          )
        else ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 12, 16, 2),
            child: Text('🏷️ PROMOÇÕES SÓ NO PET EM DIA',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFFB55400))),
          ),
          for (var i = 0; i < ofertas.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            _linhaOferta(p, ofertas[i]),
          ],
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Row(children: [
            if (zap.isNotEmpty)
              Expanded(
                child: _botao('💬 WhatsApp', const Color(0xFF25D366), Cores.branco, null, () {
                  repo.registrarEvento(p['id'].toString(), 'whatsapp');
                  launchUrl(
                      Uri.parse('https://wa.me/$zap'
                          '?text=${Uri.encodeComponent('Oi! Vim pelo app Pet em Dia 🐾')}'),
                      mode: LaunchMode.externalApplication);
                }),
              ),
            if (zap.isNotEmpty && temLocal) const SizedBox(width: 10),
            if (temLocal)
              Expanded(
                child: _botao('🧭 Como chegar', Cores.branco, Cores.verde, Cores.verde, () {
                  repo.registrarEvento(p['id'].toString(), 'rota');
                  launchUrl(
                      Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p['lat']},${p['lng']}'),
                      mode: LaunchMode.externalApplication);
                }),
              ),
          ]),
        ),
      ]);
  }

  Widget _botao(String texto, Color fundo, Color cor, Color? borda, VoidCallback aoApertar) =>
      SizedBox(
        height: 52,
        child: TextButton(
          onPressed: aoApertar,
          style: TextButton.styleFrom(
            backgroundColor: fundo,
            foregroundColor: cor,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: borda == null ? BorderSide.none : BorderSide(color: borda, width: 2),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(texto,
                maxLines: 1, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          ),
        ),
      );

  bool _usado(Map p, Map o) => _meus['${p['id']}-${o['id']}']?['usado'] == true;

  Widget _linhaOferta(Map<String, dynamic> p, Map o) {
    final usado = _usado(p, o);
    final jaPeguei = _meus['${p['id']}-${o['id']}'] != null;
    final linha = _linhaOfertaConteudo(p, o, usado, jaPeguei);
    return usado ? Opacity(opacity: 0.45, child: linha) : linha;
  }

  Widget _linhaOfertaConteudo(Map<String, dynamic> p, Map o, bool usado, bool jaPeguei) {
    final de = o['precoDe'] as num?;
    final por = o['precoPor'] as num?;
    String reais(num v) => 'R\$ ${v.toStringAsFixed(v % 1 == 0 ? 0 : 2).replaceAll('.', ',')}';
    final chave = '${p['id']}-${o['id']}';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${o['titulo'] ?? 'Promoção'}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 6, runSpacing: 4, children: [
              if (de != null)
                Text(reais(de),
                    style: const TextStyle(
                        fontSize: 14, decoration: TextDecoration.lineThrough, color: Colors.black45)),
              if (por != null)
                Text(reais(por),
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900, color: Cores.verdeOk)),
              if (o['descontoPct'] != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(8)),
                  child: Text('${o['descontoPct']}% OFF',
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w900, color: Color(0xFFB55400))),
                ),
            ]),
            if (o['validade'] != null && !usado)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text('Válido até ${_dataBr('${o['validade']}')} · 1 por cliente',
                    style: const TextStyle(fontSize: 13, color: Colors.black54)),
              ),
          ]),
        ),
        if (usado) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
                color: const Color(0xFFEDEDED), borderRadius: BorderRadius.circular(12)),
            child: const Text('✔ Já usado',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.black54)),
          ),
        ] else if (o['id'] != null) ...[
          const SizedBox(width: 8),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: _pegando == chave ? null : () => _pegarCupom(p['id'], o),
              style: FilledButton.styleFrom(
                backgroundColor: Cores.laranja,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: _pegando == chave
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Cores.branco))
                  : Text(jaPeguei ? 'Ver cupom' : 'Pegar cupom',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ]),
    );
  }

  static String _dataBr(String iso) {
    final p = iso.split('-');
    return p.length == 3 ? '${p[2]}/${p[1]}' : iso;
  }

  static String _semAcento(String t) {
    const de = 'áàâãäéèêëíìîïóòôõöúùûüç';
    const pa = 'aaaaaeeeeiiiiooooouuuuc';
    final b = StringBuffer();
    for (final c in t.toLowerCase().split('')) {
      final i = de.indexOf(c);
      b.write(i >= 0 ? pa[i] : c);
    }
    return b.toString();
  }
}
