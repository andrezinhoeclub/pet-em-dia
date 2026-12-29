import 'dart:io';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../config.dart';
import '../logica/calendario_vacinas.dart';
import '../models/pet.dart';
import '../models/vacina.dart';

const _verde = PdfColor.fromInt(0xFF0B3D2E);
const _laranja = PdfColor.fromInt(0xFFFF7A00);
const _cinza = PdfColor.fromInt(0xFFF2F2F2);
final _fmt = DateFormat('dd/MM/yyyy');

class PdfServico {
  /// Carteirinha bonita para mandar pro hotel ou vet.
  static Future<Uint8List> carteirinha(Pet pet, List<Vacina> vacinas,
      {List<File> locais = const [],
      bool comFoto = true,
      bool comDetalhes = true,
      String? contato,
      List<Map<String, dynamic>> registros = const []}) async {
    final doc = pw.Document();
    pw.ImageProvider? foto;
    final detalhes = [
      if (pet.porte != null) 'Porte ${Pet.portes[pet.porte] ?? pet.porte}',
      if (pet.microchip == 'tem') 'Microchip${pet.microchipNum != null ? ' nº ${pet.microchipNum}' : ''}',
      if (pet.emTratamento) 'Em tratamento médico',
    ];
    if (comFoto && pet.fotoUrl != null) {
      try {
        foto = await networkImage(pet.fotoUrl!);
      } catch (_) {}
    }
    final aplicadas = vacinas.where((v) => v.dataAplicada != null).toList();
    final proximas = vacinas
        .where((v) => v.dataAplicada == null && v.dataPrevista != null)
        .toList();

    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(16),
          decoration: const pw.BoxDecoration(
              color: _verde, borderRadius: pw.BorderRadius.all(pw.Radius.circular(14))),
          child: pw.Row(children: [
            if (foto != null)
              pw.ClipOval(child: pw.Image(foto, width: 70, height: 70, fit: pw.BoxFit.cover)),
            if (foto != null) pw.SizedBox(width: 14),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('Carteirinha de Vacinação',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 12)),
                pw.Text(pet.nome,
                    style: pw.TextStyle(
                        color: PdfColors.white, fontSize: 26, fontWeight: pw.FontWeight.bold)),
                pw.Text(
                    '${pet.ehCachorro ? 'Cachorro' : 'Gato'} · ${pet.raca} · ${pet.idadeTexto} · '
                    '${pet.pesoKg.toStringAsFixed(1).replaceAll('.', ',')} kg · '
                    '${pet.sexo == 'femea' ? 'Fêmea' : 'Macho'}${pet.castrado ? ' castrado(a)' : ''}',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
                pw.Text(pet.idadeAproximada ? 'Idade aproximada' : 'Nascimento: ${_fmt.format(pet.nascimento)}',
                    style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
                if (comDetalhes && detalhes.isNotEmpty)
                  pw.Text(detalhes.join(' · '), style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
                if (contato != null && contato.trim().isNotEmpty)
                  pw.Text('Tutor: $contato', style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
              ]),
            ),
          ]),
        ),
        pw.SizedBox(height: 18),
        _titulo('Vacinas aplicadas'),
        _tabela(['Vacina', 'Dose', 'Data'],
            [for (final v in aplicadas) [v.nome, v.dose, _fmt.format(v.dataAplicada!)]]),
        pw.SizedBox(height: 14),
        _titulo('Próximas vacinas'),
        _tabela(['Vacina', 'Dose', 'Previsão'],
            [for (final v in proximas) [v.nome, v.dose, _fmt.format(v.dataPrevista!)]]),
        if (registros.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _titulo('Consultas, exames e receitas'),
          _tabela(['Data', 'Tipo', 'Descrição', 'Veterinário'], [
            for (final r in registros)
              [
                r['data'] == null ? '' : _fmt.format(DateTime.parse('${r['data']}')),
                const {'consulta': 'Consulta', 'exame': 'Exame', 'receita': 'Receita', 'documento': 'Documento'}[r['tipo']] ?? '',
                [r['titulo'], if ((r['notas'] ?? '').toString().isNotEmpty) r['notas']].join(' — '),
                [if (r['vet_nome'] != null) r['vet_nome'], if (r['vet_crmv'] != null) 'CRMV ${r['vet_crmv']}'].join(' · '),
              ]
          ]),
        ],
        if (pet.carteirinhaLinks.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _titulo('Carteirinha online'),
          for (final url in pet.carteirinhaLinks)
            pw.UrlLink(
              destination: url,
              child: pw.Text(url,
                  style: const pw.TextStyle(
                      fontSize: 11, color: PdfColors.blue800, decoration: pw.TextDecoration.underline)),
            ),
        ],
        pw.SizedBox(height: 20),
        pw.Text(avisoVeterinario,
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
        pw.Text('Gerado pelo app Pet em Dia em ${_fmt.format(DateTime.now())}.',
            style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      ],
    ));
    // Fotos da carteirinha de papel, uma por página.
    final imagens = <pw.ImageProvider>[];
    for (final url in pet.carteirinhaFotos) {
      try {
        imagens.add(await networkImage(url));
      } catch (_) {}
    }
    for (final f in locais) {
      try {
        imagens.add(pw.MemoryImage(await f.readAsBytes()));
      } catch (_) {}
    }
    for (final img in imagens) {
      try {
        doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(28),
          build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            _titulo('Carteirinha de papel — ${pet.nome}'),
            pw.Expanded(child: pw.Center(child: pw.Image(img, fit: pw.BoxFit.contain))),
          ]),
        ));
      } catch (_) {}
    }
    return doc.save();
  }

  static pw.Widget _titulo(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 6),
        child: pw.Text(t,
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _verde)),
      );

  static pw.Widget _tabela(List<String> cab, List<List<String>> linhas) {
    if (linhas.isEmpty) {
      return pw.Text('Nenhuma registrada.', style: const pw.TextStyle(fontSize: 11));
    }
    return pw.TableHelper.fromTextArray(
      headers: cab,
      data: linhas,
      headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold),
      headerDecoration: const pw.BoxDecoration(color: _laranja),
      oddRowDecoration: const pw.BoxDecoration(color: _cinza),
      cellPadding: const pw.EdgeInsets.all(7),
      cellStyle: const pw.TextStyle(fontSize: 11),
    );
  }

  /// Abre o menu de compartilhar já com o PDF (o tutor escolhe WhatsApp).
  static Future<void> enviarCarteirinha(Pet pet, List<Vacina> vacinas,
      {List<File> locais = const [],
      bool comFoto = true,
      bool comDetalhes = true,
      String? contato,
      List<Map<String, dynamic>> registros = const []}) async {
    final bytes = await carteirinha(pet, vacinas,
        locais: locais, comFoto: comFoto, comDetalhes: comDetalhes, contato: contato, registros: registros);
    await Share.shareXFiles(
      [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'Carteirinha ${pet.nome}.pdf')],
      text: 'Carteirinha de vacinação ${pet.doNome} (Pet em Dia)',
    );
  }

  /// Folha A4 com 6 plaquinhas redondas para imprimir em casa.
  static Future<Uint8List> plaquinhas(Pet pet) async {
    final doc = pw.Document();
    final url = urlDoQr(pet.qrId ?? '');
    pw.Widget plaquinha() => pw.Container(
          width: 170,
          height: 170,
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            shape: pw.BoxShape.circle,
            border: pw.Border.all(color: _verde, width: 3),
          ),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            pw.Text('Se me achar, me devolve?',
                style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _verde)),
            pw.SizedBox(height: 4),
            pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(), data: url, width: 88, height: 88, color: _verde),
            pw.SizedBox(height: 4),
            pw.Text(pet.nome,
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _laranja)),
          ]),
        );

    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Column(children: [
        pw.Text('Plaquinhas ${pet.doNome} — recorte e plastifique',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _verde)),
        pw.SizedBox(height: 20),
        pw.Wrap(spacing: 20, runSpacing: 20, children: List.generate(6, (_) => plaquinha())),
      ]),
    ));
    return doc.save();
  }

  static Future<void> imprimirPlaquinhas(Pet pet) async {
    final bytes = await plaquinhas(pet);
    await Printing.layoutPdf(onLayout: (_) async => bytes, name: 'Plaquinha ${pet.nome}');
  }

  /// Diário de saúde dos últimos 30 dias, para mostrar ao veterinário.
  static Future<void> enviarSintomas(Pet pet, List<Map<String, dynamic>> itens) async {
    final doc = pw.Document();
    final fotos = <String, pw.ImageProvider>{};
    for (final it in itens) {
      for (final u in List<String>.from(it['fotos'] ?? const []).take(2)) {
        try {
          fotos[u] = await networkImage(u);
        } catch (_) {}
      }
    }
    final fmt = DateFormat('dd/MM/yyyy HH:mm');
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      build: (_) => [
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: const pw.BoxDecoration(color: _verde, borderRadius: pw.BorderRadius.all(pw.Radius.circular(10))),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text('Diário de saúde · ${pet.nome}',
                style: pw.TextStyle(color: PdfColors.white, fontSize: 20, fontWeight: pw.FontWeight.bold)),
            pw.Text('${pet.raca} · ${pet.idadeTexto} · ${pet.pesoKg.toStringAsFixed(1)} kg · últimos 30 dias',
                style: const pw.TextStyle(color: PdfColors.white, fontSize: 12)),
          ]),
        ),
        pw.SizedBox(height: 14),
        if (itens.isEmpty) pw.Text('Nenhum sintoma anotado nos últimos 30 dias.'),
        for (final it in itens)
          pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 10),
            padding: const pw.EdgeInsets.all(10),
            decoration: const pw.BoxDecoration(color: _cinza, borderRadius: pw.BorderRadius.all(pw.Radius.circular(8))),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(fmt.format(DateTime.parse('${it['criado_em']}').toLocal()),
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _laranja)),
              if ((it['etiquetas'] as List? ?? []).isNotEmpty)
                pw.Text((it['etiquetas'] as List).join(' · '), style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              if ('${it['texto'] ?? ''}'.isNotEmpty) pw.Text('${it['texto']}'),
              pw.Row(children: [
                for (final u in List<String>.from(it['fotos'] ?? const []).take(2))
                  if (fotos[u] != null)
                    pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 6, right: 6),
                        child: pw.Image(fotos[u]!, width: 140, height: 105, fit: pw.BoxFit.cover)),
              ]),
            ]),
          ),
      ],
    ));
    final bytes = await doc.save();
    await Share.shareXFiles(
      [XFile.fromData(bytes, mimeType: 'application/pdf', name: 'Diario de saude ${pet.nome}.pdf')],
      text: 'Diário de saúde ${pet.doNome} — últimos 30 dias (Pet em Dia)',
    );
  }
}
