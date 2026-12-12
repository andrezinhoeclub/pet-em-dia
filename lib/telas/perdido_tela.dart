import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../models/pet.dart';
import '../servicos/cuidados.dart';
import '../tema.dart';
import '../widgets/comuns.dart';

/// 🆘 Modo Pet Perdido: marca onde viu por último, avisa quem está a 3 km
/// e gera o cartaz "PROCURA-SE".
class PerdidoTela extends StatefulWidget {
  final Pet pet;
  const PerdidoTela({super.key, required this.pet});
  @override
  State<PerdidoTela> createState() => _PerdidoTelaState();
}

class _PerdidoTelaState extends State<PerdidoTela> {
  final _mapa = MapController();
  final _local = TextEditingController();
  late final _descricao = TextEditingController(
      text: '${widget.pet.raca}${widget.pet.sexo == 'femea' ? ', fêmea' : ', macho'}');
  LatLng? _ponto;
  Map<String, dynamic>? _ativo;
  bool _enviando = false;
  final _cartaz = GlobalKey();

  @override
  void initState() {
    super.initState();
    Cuidados.perdidoAtivo(widget.pet.id).then((a) {
      if (!mounted || a == null) return;
      setState(() {
        _ativo = a;
        _ponto = LatLng((a['lat'] as num).toDouble(), (a['lng'] as num).toDouble());
        _local.text = a['local_texto'] ?? '';
        _descricao.text = a['descricao'] ?? _descricao.text;
      });
      try {
        _mapa.move(_ponto!, 15);
      } catch (_) {}
    }).catchError((_) {});
    _ondeEstou();
  }

  Future<void> _ondeEstou() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
      if (!mounted || _ponto != null) return;
      setState(() => _ponto = LatLng(pos.latitude, pos.longitude));
      try {
        _mapa.move(_ponto!, 15);
      } catch (_) {}
    } catch (_) {}
  }

  Future<void> _avisar() async {
    if (_ponto == null) return avisar(context, 'Toque no mapa onde o pet foi visto por último.', erro: true);
    setState(() => _enviando = true);
    try {
      await Cuidados.avisarPerdido(
          widget.pet.id, _ponto!.latitude, _ponto!.longitude, _local.text.trim(), _descricao.text.trim());
      final a = await Cuidados.perdidoAtivo(widget.pet.id);
      if (!mounted) return;
      setState(() => _ativo = a);
      avisar(context, 'Pronto! Quem usa o Pet em Dia a até 3 km está sendo avisado. 📣');
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'avisar os vizinhos'), erro: true);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _achei() async {
    try {
      await Cuidados.encontrado(widget.pet.id);
      if (!mounted) return;
      setState(() => _ativo = null);
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('🎉 Que alegria!', textAlign: TextAlign.center),
          content: Text('Que bom que ${widget.pet.oNome} voltou para casa!',
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 18)),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Oba!'))],
        ),
      );
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'marcar como encontrado'), erro: true);
    }
  }

  Future<void> _compartilharCartaz() async {
    try {
      final caixa = _cartaz.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final img = await caixa.toImage(pixelRatio: 3);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      final arq = File('${Directory.systemTemp.path}/procura-se-${widget.pet.nome}.png');
      await arq.writeAsBytes(png!.buffer.asUint8List());
      await SharePlus.instance.share(ShareParams(
        files: [XFile(arq.path)],
        text: '🆘 PROCURA-SE: ${widget.pet.nome}. Visto por último: '
            '${_local.text.isEmpty ? 'perto de casa' : _local.text}. Se viu, avise: ${urlDoQr(widget.pet.qrId ?? '')} · @petemdia_app',
      ));
    } catch (e) {
      if (mounted) avisar(context, motivoErro(e, 'gerar o cartaz'), erro: true);
    }
  }

  Widget _cartazWidget() {
    final pet = widget.pet;
    return RepaintBoundary(
      key: _cartaz,
      child: Container(
        width: 330,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: const Color(0xFFFFEB3B), borderRadius: BorderRadius.circular(16)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('PROCURA-SE',
              style: TextStyle(fontSize: 38, fontWeight: FontWeight.w900, color: Color(0xFFD32F2F), letterSpacing: 2)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: pet.fotoUrl != null
                ? Image.network(pet.fotoUrl!, width: 260, height: 200, fit: BoxFit.cover)
                : Container(
                    width: 260,
                    height: 200,
                    color: const Color(0xFFC9A46A),
                    alignment: Alignment.center,
                    child: Text(pet.ehCachorro ? '🐕' : '🐈', style: const TextStyle(fontSize: 90))),
          ),
          const SizedBox(height: 8),
          Text(pet.nome.toUpperCase(),
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w900, color: Colors.black)),
          Text(_descricao.text, textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, color: Colors.black87, fontWeight: FontWeight.w700)),
          if (_local.text.isNotEmpty)
            Text('Visto por último: ${_local.text}',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.black87)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFD32F2F), borderRadius: BorderRadius.circular(10)),
            child: const Text('Viu? Escaneie o QR da coleira\nou chame no link abaixo',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
          ),
          const SizedBox(height: 6),
          Text(urlDoQr(pet.qrId ?? '').replaceFirst('https://', ''),
              style: const TextStyle(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w700)),
          const Text('Pet em Dia 🐾 @petemdia_app', style: TextStyle(fontSize: 12, color: Colors.black54)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sumido = _ativo != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(sumido ? '🆘 ${widget.pet.nome} sumiu' : '🆘 Meu pet sumiu!'),
        backgroundColor: const Color(0xFFD32F2F),
        foregroundColor: Cores.branco,
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (sumido)
          Container(
            padding: const EdgeInsets.all(14),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(16)),
            child: Text('📣 Os vizinhos a até 3 km já foram avisados. Quem escanear o QR da coleira '
                'vê que ${widget.pet.ele} está ${widget.pet.g('sumido', 'sumida')} e pode te mandar mensagem.',
                style: const TextStyle(fontSize: 16)),
          ),
        const Text('Onde viu pela última vez? Toque no mapa.',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Cores.verde)),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 240,
            child: FlutterMap(
              mapController: _mapa,
              options: MapOptions(
                initialCenter: _ponto ?? const LatLng(-25.444, -49.19),
                initialZoom: 14,
                onTap: (_, p) => setState(() => _ponto = p),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'br.com.petemdia.app',
                ),
                if (_ponto != null)
                  CircleLayer(circles: [
                    CircleMarker(
                        point: _ponto!,
                        radius: 3000,
                        useRadiusInMeter: true,
                        color: const Color(0x14D32F2F),
                        borderColor: const Color(0xFFD32F2F),
                        borderStrokeWidth: 2),
                  ]),
                if (_ponto != null)
                  MarkerLayer(markers: [
                    Marker(
                        point: _ponto!,
                        width: 40,
                        height: 40,
                        child: const Icon(Icons.location_on, color: Color(0xFFD32F2F), size: 40)),
                  ]),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _local,
          style: const TextStyle(fontSize: 17),
          decoration: const InputDecoration(labelText: 'Ponto de referência (ex: Parque das Águas)'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _descricao,
          style: const TextStyle(fontSize: 17),
          maxLines: 2,
          decoration: InputDecoration(labelText: 'Como ${widget.pet.ele} é? (cor, coleira, se é dócil)'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        BotaoGrande(sumido ? '📣 Avisar os vizinhos de novo' : '📣 Avisar vizinhos (3 km)',
            cor: const Color(0xFFD32F2F), carregando: _enviando, aoApertar: _enviando ? null : _avisar),
        const SizedBox(height: 22),
        const Text('Cartaz pronto',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Cores.verde)),
        const SizedBox(height: 8),
        Center(child: _cartazWidget()),
        const SizedBox(height: 12),
        BotaoGrande('🖼️ Compartilhar cartaz', cor: Cores.verde, aoApertar: _compartilharCartaz),
        if (sumido) ...[
          const SizedBox(height: 22),
          BotaoGrande('🎉 Encontrei ${widget.pet.oNome}!', cor: Cores.verdeOk, aoApertar: _achei),
        ],
        const SizedBox(height: 24),
      ]),
    );
  }
}
