import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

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
  const DescontosTela({super.key, this.filtro});
  @override
  State<DescontosTela> createState() => _DescontosTelaState();
}

class _DescontosTelaState extends State<DescontosTela> {
  // Centro de Pinhais (usado enquanto não temos a localização).
  static const _pinhais = LatLng(-25.4447, -49.1925);
  LatLng? _eu;
  String? _pegando;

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
      if (mounted) setState(() => _eu = LatLng(pos.latitude, pos.longitude));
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
      appBar: AppBar(title: Text(widget.filtro == null ? 'Descontos' : 'Ofertas de ${widget.filtro}')),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: repo.parceiros(),
        builder: (context, snap) {
          var parceiros = snap.data ?? [];
          if (widget.filtro != null) {
            parceiros = parceiros.where((p) => (p['ofertas'] as List? ?? []).any((o) =>
                '${o['categoria']} ${o['titulo']}'.toLowerCase().contains(widget.filtro!))).toList();
          }
          parceiros.sort((a, b) => (_km(a) ?? 999).compareTo(_km(b) ?? 999));

          return ListView(padding: const EdgeInsets.all(16), children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: SizedBox(
                height: 200,
                child: FlutterMap(
                  options: MapOptions(initialCenter: _eu ?? _pinhais, initialZoom: 13),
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
              const Vazio('🏷️', 'Ainda não temos parceiros por aqui.\nEm breve!'),
            for (final p in parceiros)
              for (final o in (p['ofertas'] as List? ?? []).cast<Map>()) ...[
                _cardOferta(p, o),
                const SizedBox(height: 12),
              ],
          ]);
        },
      ),
    );
  }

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
              child: Text('${o['titulo']}',
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            ),
            if (km != null)
              Text('${km.toStringAsFixed(1).replaceAll('.', ',')} km',
                  style: const TextStyle(fontSize: 15, color: Colors.black54)),
          ]),
          Text('${p['nome']}', style: const TextStyle(fontSize: 15, color: Colors.black54)),
          const SizedBox(height: 6),
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            if (de != null)
              Text(reais(de),
                  style: const TextStyle(
                      fontSize: 15, decoration: TextDecoration.lineThrough, color: Colors.black45)),
            if (por != null)
              Text(reais(por),
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Cores.verdeOk)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(10)),
              child: Text('${o['descontoPct']}% OFF só Pet em Dia',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFB55400))),
            ),
          ]),
          const SizedBox(height: 12),
          BotaoGrande('Pegar Cupom',
              altura: 58,
              carregando: _pegando == chave,
              aoApertar: () => _pegarCupom(p['id'], o)),
        ]),
      ),
    );
  }
}
