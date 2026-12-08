import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// TELA 7 — Descontos perto de você (petshops parceiros).
///
/// Cada parceiro no Supabase (tabela "parceiros", ofertas em JSON):
/// { nome, endereco, lat, lng, ativo: true,
///   ofertas: [ { id, titulo, precoDe, precoPor, descontoPct, categoria } ] }
class DescontosTela extends StatefulWidget {
  final String? filtro; // ex: 'ração' quando vem do botão "Pedir agora"
  final String tipoInicial; // 'petshop' | 'veterinario'
  const DescontosTela({super.key, this.filtro, this.tipoInicial = 'petshop'});
  @override
  State<DescontosTela> createState() => _DescontosTelaState();
}

class _DescontosTelaState extends State<DescontosTela> {
  // Centro de Pinhais (usado enquanto não temos a localização).
  static const _pinhais = LatLng(-25.4447, -49.1925);
  LatLng? _eu;
  String? _pegando;
  late String _tipo = widget.tipoInicial; // 'petshop' | 'veterinario'
  double? _raioKm = 15; // null = todos
  String _cidade = '';
  final _mapa = MapController();

  @override
  void initState() {
    super.initState();
    _localizar();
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
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para gerar o cupom. Verifique a internet.', erro: true);
    } finally {
      if (mounted) setState(() => _pegando = null);
    }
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
          if (widget.filtro != null) {
            parceiros = parceiros.where((p) => (p['ofertas'] as List? ?? []).any((o) =>
                '${o['categoria']} ${o['titulo']}'.toLowerCase().contains(widget.filtro!))).toList();
          }
          // Busca por cidade (ou bairro/endereço) tem prioridade sobre o raio.
          final busca = _cidade.trim().toLowerCase();
          if (busca.isNotEmpty) {
            parceiros = parceiros
                .where((p) => '${p['cidade'] ?? ''} ${p['endereco'] ?? ''} ${p['nome'] ?? ''}'
                    .toLowerCase()
                    .contains(busca))
                .toList();
          } else if (_raioKm != null && _eu != null) {
            parceiros = parceiros.where((p) => (_km(p) ?? 0) <= _raioKm!).toList();
          }
          parceiros.sort((a, b) => (_km(a) ?? 999).compareTo(_km(b) ?? 999));

          return ListView(padding: const EdgeInsets.all(16), children: [
            if (widget.filtro == null) ...[
              Row(children: [
                _abaTipo('petshop', '🏪 Petshops'),
                const SizedBox(width: 10),
                _abaTipo('veterinario', '🩺 Veterinários'),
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
            if (snap.hasData && parceiros.isEmpty)
              Vazio(_tipo == 'veterinario' ? '🩺' : '🏷️',
                  'Ainda não temos ${_tipo == 'veterinario' ? 'veterinários' : 'petshops'} parceiros por aqui.\nEm breve!'),
            for (final p in parceiros) ...[
              if ((p['ofertas'] as List? ?? []).isEmpty)
                _cardOferta(p, const {})
              else
                for (final o in (p['ofertas'] as List).cast<Map>()) ...[
                  _cardOferta(p, o),
                  const SizedBox(height: 12),
                ],
              if ((p['ofertas'] as List? ?? []).isEmpty) const SizedBox(height: 12),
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
                style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: _tipo == tipo ? const Color(0xFFB55400) : Colors.black87)),
          ),
        ),
      );

  Widget _cardOferta(Map<String, dynamic> p, Map o) {
    final km = _km(p);
    final de = o['precoDe'] as num?;
    final por = o['precoPor'] as num?;
    String reais(num v) => 'R\$ ${v.toStringAsFixed(v % 1 == 0 ? 0 : 2).replaceAll('.', ',')}';
    final chave = '${p['id']}-${o['id']}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('${o['titulo'] ?? p['nome']}',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            ),
            if (km != null)
              Text('${km.toStringAsFixed(1).replaceAll('.', ',')} km',
                  style: const TextStyle(fontSize: 15, color: Colors.black54)),
          ]),
          Text([
            if (o['titulo'] != null) '${p['nome']}',
            if ((p['descricao'] ?? '').toString().isNotEmpty) '${p['descricao']}',
            if (p['atende_24h'] == true) '24h',
            if (p['domiciliar'] == true) 'Atende em casa',
          ].join(' · '), style: const TextStyle(fontSize: 15, color: Colors.black54)),
          const SizedBox(height: 6),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            if (de != null)
              Text(reais(de),
                  style: const TextStyle(
                      fontSize: 15, decoration: TextDecoration.lineThrough, color: Colors.black45)),
            if (por != null)
              Text(reais(por),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Cores.verdeOk)),
            if (o['descontoPct'] != null) Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(10)),
              child: Text('${o['descontoPct']}% OFF só Pet em Dia',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFB55400))),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            if (o['id'] != null)
              Expanded(
                child: BotaoGrande('Pegar Cupom',
                    altura: 56,
                    carregando: _pegando == chave,
                    aoApertar: () => _pegarCupom(p['id'], o)),
              ),
            if (o['id'] != null && (p['whatsapp'] ?? '').toString().isNotEmpty)
              const SizedBox(width: 10),
            if ((p['whatsapp'] ?? '').toString().isNotEmpty)
              Expanded(
                child: BotaoGrande('WhatsApp',
                    icone: Icons.chat,
                    altura: 56,
                    cor: Cores.verde,
                    contorno: true,
                    aoApertar: () => launchUrl(
                        Uri.parse('https://wa.me/${p['whatsapp'].toString().replaceAll(RegExp(r'\D'), '')}'
                            '?text=${Uri.encodeComponent('Oi! Vim pelo app Pet em Dia 🐾')}'),
                        mode: LaunchMode.externalApplication)),
              ),
          ]),
        ]),
      ),
    );
  }
}
