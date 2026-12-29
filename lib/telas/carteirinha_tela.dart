import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../logica/calendario_vacinas.dart';
import '../logica/doses.dart';
import '../logica/racas.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import 'package:url_launcher/url_launcher.dart';

import '../servicos/estado_app.dart';
import '../servicos/fotos_carteirinha.dart';
import '../servicos/notificacoes.dart';
import '../servicos/ocr_carteirinha.dart';
import '../servicos/pdf_servico.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'descontos_tela.dart';
import 'plus_tela.dart';

final _fmt = DateFormat('dd/MM/yyyy');

/// TELA 4 — Carteirinha Digital.
class CarteirinhaTela extends StatefulWidget {
  final Pet pet;
  const CarteirinhaTela({super.key, required this.pet});
  @override
  State<CarteirinhaTela> createState() => _CarteirinhaTelaState();
}

class _CarteirinhaTelaState extends State<CarteirinhaTela> {
  bool _lendo = false;
  bool _gerandoPdf = false;
  double _kgPorComprimido = 10;

  Pet get pet => widget.pet;
  List<File> _locais = [];

  @override
  void initState() {
    super.initState();
    _carregarLocais(enviar: true);
  }

  @override
  void didUpdateWidget(covariant CarteirinhaTela old) {
    super.didUpdateWidget(old);
    if (old.pet.id != widget.pet.id) _carregarLocais(enviar: true);
  }

  Future<void> _carregarLocais({bool enviar = false}) async {
    if (enviar) await FotosCarteirinha.enviarPendentes(pet.id);
    final l = await FotosCarteirinha.locais(pet.id);
    if (mounted) setState(() => _locais = l);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Carteirinha ${pet.doNome}')),
      body: StreamBuilder<List<Vacina>>(
        stream: repo.vacinas(pet.id),
        builder: (context, snap) {
          final vacinas = snap.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final v in vacinas) ...[
              _LinhaVacina(v, aoTocar: () => _tocarVacina(v)),
              const SizedBox(height: 8),
            ],
            const SizedBox(height: 8),
            if (pet.carteirinhaFotos.isNotEmpty || _locais.isNotEmpty) ...[
              const Text('📄 Carteirinha de papel',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              SizedBox(
                height: 130,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final f in _locais)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => _verFoto(null, local: f),
                        child: Stack(children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.file(f, width: 100, height: 130, fit: BoxFit.cover),
                          ),
                          const Positioned(
                            right: 4,
                            top: 4,
                            child: CircleAvatar(
                                radius: 13,
                                backgroundColor: Cores.amarelo,
                                child: Text('⏳', style: TextStyle(fontSize: 12))),
                          ),
                        ]),
                      ),
                    ),
                  for (final url in pet.carteirinhaFotos)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: GestureDetector(
                        onTap: () => _verFoto(url),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.network(url, width: 100, height: 130, fit: BoxFit.cover),
                        ),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            if (pet.carteirinhaLinks.isNotEmpty) ...[
              const Text('🔗 Carteirinha online',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              for (final url in pet.carteirinhaLinks)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.open_in_new, color: Cores.verde),
                    title: Text(Uri.tryParse(url)?.host ?? url,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                    subtitle: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: Cores.vermelho),
                      onPressed: () async {
                        try {
                          await repo.removerLinkCarteirinha(pet.id, url);
                        } catch (_) {
                          if (mounted) avisar(context, 'Não deu para remover. Confira a internet.', erro: true);
                        }
                      },
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            BotaoGrande('Ler carteirinha de papel (foto ou celular)',
                icone: Icons.photo_camera,
                cor: Cores.verde,
                carregando: _lendo,
                aoApertar: () => _lerFoto(vacinas)),
            const SizedBox(height: 10),
            BotaoGrande('Enviar pro Hotel / Vet',
                icone: Icons.picture_as_pdf,
                carregando: _gerandoPdf,
                aoApertar: () => _enviarPdf(vacinas)),
            const SizedBox(height: 18),
            _cardDoses(),
            const SizedBox(height: 12),
            for (final a in avisosDaRaca(pet.raca, pet.pesoKg, pet.ehCachorro))
              _aviso('⚠️ $a'),
            _aviso(avisoVeterinario),
            const SizedBox(height: 20),
          ]);
        },
      ),
    );
  }

  Widget _aviso(String t) => Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(14)),
        child: Text(t, style: const TextStyle(fontSize: 15, color: Color(0xFF6B5200))),
      );

  Widget _cardDoses() {
    final verm = doseVermifugo(pesoKg: pet.pesoKg, kgPorComprimido: _kgPorComprimido);
    final pulga = faixaAntipulgas(pesoKg: pet.pesoKg, ehCachorro: pet.ehCachorro);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pelo peso (${pet.pesoKg.toStringAsFixed(1).replaceAll('.', ',')} kg)',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          const Text('🪱 Vermífugo', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Row(children: [
            const Text('Na caixa diz: 1 comprimido a cada ', style: TextStyle(fontSize: 15)),
            DropdownButton<double>(
              value: _kgPorComprimido,
              items: [for (final k in [2.5, 5.0, 10.0, 20.0, 35.0, 40.0])
                DropdownMenuItem(value: k, child: Text('${k.toString().replaceAll('.0', '').replaceAll('.', ',')} kg'))],
              onChanged: (v) => setState(() => _kgPorComprimido = v!),
            ),
          ]),
          Text('Dose: ${verm.texto}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (verm.alerta != null)
            Text(verm.alerta!, style: const TextStyle(fontSize: 14, color: Cores.vermelho)),
          const Divider(height: 26),
          const Text('🐜 Antipulgas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(pulga.texto, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          if (pulga.alerta != null)
            Text(pulga.alerta!, style: const TextStyle(fontSize: 14, color: Cores.vermelho)),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: _mudarPeso,
            icon: const Icon(Icons.monitor_weight),
            label: const Text('Atualizar peso', style: TextStyle(fontSize: 17)),
          ),
        ]),
      ),
    );
  }

  Future<void> _mudarPeso() async {
    final c = TextEditingController(text: pet.pesoKg.toString().replaceAll('.', ','));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Peso atual (kg)'),
        content: TextField(
            controller: c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 24)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
        ],
      ),
    );
    final kg = double.tryParse(c.text.replaceAll(',', '.'));
    if (ok != true || kg == null || kg <= 0) return;
    try {
      await repo.atualizarPeso(pet.id, kg);
    } on LimitePlano catch (e) {
      if (mounted) avisar(context, e.mensagem, erro: true);
    } catch (_) {
      if (mounted) avisar(context, 'Não deu para salvar. Confira a internet.', erro: true);
    }
  }

  /// Tocar numa vacina: marcar como aplicada (ou informar a última dose).
  Future<void> _tocarVacina(Vacina v) async {
    if (v.dataAplicada != null) return;
    final informar = v.dataPrevista == null;
    final data = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(DateTime.now().year - 5),
      lastDate: DateTime.now(),
      helpText: informar
          ? 'Quando foi a última ${v.nome}?'
          : 'Em que dia ${pet.oNome} tomou a ${v.nome}?',
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (data == null) return;
    await repo.marcarAplicada(pet.id, v, data);
    Notificacoes.sincronizar();
    if (mounted) avisar(context, '${v.nome} marcada. ✅');
  }

  /// Foto da carteirinha de papel → OCR → tutor confere → salva.
  Future<void> _lerFoto(List<Vacina> atuais) async {
    final origem = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Carteirinha de papel',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 14),
            BotaoGrande('Tirar foto agora',
                icone: Icons.photo_camera,
                aoApertar: () => Navigator.pop(ctx, ImageSource.camera)),
            const SizedBox(height: 10),
            BotaoGrande('Importar do celular',
                icone: Icons.photo_library,
                cor: Cores.verde,
                contorno: true,
                aoApertar: () => Navigator.pop(ctx, ImageSource.gallery)),
            const SizedBox(height: 6),
            const Text('Pode ser foto da galeria, print ou imagem recebida no WhatsApp.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: Colors.black54)),
            const SizedBox(height: 10),
            BotaoGrande('Colar link da carteirinha online',
                icone: Icons.link,
                cor: Cores.verde,
                contorno: true,
                aoApertar: () {
                  Navigator.pop(ctx);
                  _colarLink();
                }),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(
                    builder: (_) => const DescontosTela(tipoInicial: 'veterinario')));
              },
              child: const Text('Não tem carteirinha? Ver veterinários parceiros',
                  style: TextStyle(fontSize: 16, decoration: TextDecoration.underline)),
            ),
          ]),
        ),
      ),
    );
    if (origem == null) return;
    final x = await ImagePicker().pickImage(source: origem, maxWidth: 2000, imageQuality: 90);
    if (x == null) return;
    setState(() => _lendo = true);
    // Guarda a foto da carteirinha: no celular na hora, na nuvem quando der.
    final erroEnvio = await FotosCarteirinha.guardar(pet.id, File(x.path));
    await _carregarLocais();
    if (erroEnvio != null && mounted) {
      avisar(context,
          'Foto guardada no celular. Vai para a nuvem quando der certo'
          '${erroEnvio.contains('carteirinha_fotos') ? ' (falta rodar o SQL novo no Supabase)' : ''}.');
    }
    List<Vacina> achadas = [];
    String? erroLeitura;
    try {
      achadas = await OcrCarteirinha.ler(File(x.path));
    } catch (e) {
      erroLeitura = e.toString();
    }
    if (!mounted) return;
    setState(() => _lendo = false);
    final soltas = erroLeitura == null ? OcrCarteirinha.datasSoltas : <DateTime>[];
    if (erroLeitura != null) {
      return avisar(context,
          'O leitor do celular falhou: ${erroLeitura.length > 80 ? erroLeitura.substring(0, 80) : erroLeitura}',
          erro: true);
    }
    if (achadas.isEmpty && soltas.isEmpty) {
      return avisar(context,
          'Não achei datas na imagem. Tente com mais luz e a carteirinha reta, '
          'ou toque na vacina da lista para informar a data na mão.',
          erro: true);
    }
    const opcoes = ['Ignorar', 'V10', 'V8', 'V4', 'V3', 'Antirrábica', 'Gripe Canina',
        'Giárdia', 'Leishmaniose', 'FeLV'];
    final marcadas = List<bool>.filled(achadas.length, true);
    final nomesSoltas = List<String>.filled(soltas.length, 'Ignorar');
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(achadas.isNotEmpty ? 'Achei estas vacinas' : 'Achei estas datas'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              if (achadas.isNotEmpty)
                const Text('Confira e desmarque o que estiver errado:',
                    style: TextStyle(fontSize: 15)),
              for (var i = 0; i < achadas.length; i++)
                CheckboxListTile(
                  value: marcadas[i],
                  onChanged: (v) => setD(() => marcadas[i] = v ?? false),
                  title: Text(achadas[i].nome, style: const TextStyle(fontSize: 18)),
                  subtitle: Text(_fmt.format(achadas[i].dataAplicada!)),
                ),
              if (soltas.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text('Achei estas datas mas não o nome da vacina. Qual vacina é cada uma?',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                for (var i = 0; i < soltas.length; i++)
                  Row(children: [
                    SizedBox(
                        width: 100,
                        child: Text(_fmt.format(soltas[i]),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                    Expanded(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        value: nomesSoltas[i],
                        items: [for (final o in opcoes) DropdownMenuItem(value: o, child: Text(o))],
                        onChanged: (v) => setD(() => nomesSoltas[i] = v ?? 'Ignorar'),
                      ),
                    ),
                  ]),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (confirmar != true) return;
    final escolhidas = [
      for (var i = 0; i < achadas.length; i++) if (marcadas[i]) achadas[i],
      for (var i = 0; i < soltas.length; i++)
        if (nomesSoltas[i] != 'Ignorar')
          Vacina(id: '', nome: nomesSoltas[i], dose: 'Dose registrada',
              dataAplicada: soltas[i], origem: 'ocr'),
    ];
    if (escolhidas.isEmpty) return;
    await repo.importarVacinas(pet.id, escolhidas);

    // Se havia "informe a última dose", usa a data mais recente lida.
    for (final pendente in atuais.where((v) => v.status() == StatusVacina.informar)) {
      final mesmas = escolhidas.where((e) => _mesmaVacina(e.nome, pendente.nome)).toList();
      if (mesmas.isEmpty) continue;
      final ultima = mesmas.map((e) => e.dataAplicada!).reduce((a, b) => a.isAfter(b) ? a : b);
      await repo.marcarAplicada(pet.id, pendente, ultima);
    }
    Notificacoes.sincronizar();
    if (mounted) avisar(context, '${escolhidas.length} vacinas salvas. ✅');
  }

  void _verFoto(String? url, {File? local}) => showDialog(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
                child: InteractiveViewer(
                    child: local != null ? Image.file(local) : Image.network(url!))),
            if (local != null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('⏳ Salva no celular, esperando internet para ir à nuvem.',
                    style: TextStyle(fontSize: 14)),
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: TextButton.icon(
                    icon: const Icon(Icons.delete_outline, color: Cores.vermelho),
                    label: const Text('Remover foto', style: TextStyle(color: Cores.vermelho, fontSize: 16)),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      try {
                        if (local != null) {
                          await FotosCarteirinha.apagarLocal(local);
                          await _carregarLocais();
                        } else {
                          await repo.removerFotoCarteirinha(pet.id, url!);
                        }
                      } catch (_) {
                        if (mounted) avisar(context, 'Não deu para remover. Confira a internet.', erro: true);
                      }
                    },
                  ),
                ),
                Expanded(
                  child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Fechar', style: TextStyle(fontSize: 16))),
                ),
              ]),
            ),
          ]),
        ),
      );

  /// Carteirinha online: a clínica manda um link (WhatsApp, e-mail...).
  Future<void> _colarLink() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Link da carteirinha online'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Cole o link que a clínica ou o veterinário te mandou.',
              style: TextStyle(fontSize: 16)),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            keyboardType: TextInputType.url,
            style: const TextStyle(fontSize: 17),
            decoration: const InputDecoration(hintText: 'https://...'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Salvar')),
        ],
      ),
    );
    if (ok != true) return;
    var url = c.text.trim();
    if (url.isEmpty) return;
    if (!url.startsWith('http')) url = 'https://$url';
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty || !u.host.contains('.')) {
      if (mounted) avisar(context, 'Esse link não parece certo. Confira e cole de novo.', erro: true);
      return;
    }
    try {
      await repo.adicionarLinkCarteirinha(pet.id, url);
      if (mounted) avisar(context, 'Link salvo! 🔗');
    } catch (e) {
      if (mounted) {
        avisar(context,
            e.toString().contains('carteirinha_links')
                ? 'Falta rodar o SQL novo no Supabase.'
                : 'Não deu para salvar. Confira a internet.',
            erro: true);
      }
    }
  }

  bool _mesmaVacina(String lida, String app) {
    const multiplasCao = {'V8', 'V10'};
    const multiplasGato = {'V3', 'V4', 'V5', 'V3/V4', 'V3/V4/V5'};
    if (lida == app) return true;
    if (multiplasCao.contains(lida) && multiplasCao.contains(app)) return true;
    if (multiplasGato.contains(lida) && multiplasGato.contains(app)) return true;
    return false;
  }

  Future<void> _enviarPdf(List<Vacina> vacinas) async {
    if (!estado.plus) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
      return;
    }
    // Opções do PDF: o que vai junto.
    var comFoto = true, comDetalhes = true, comContato = false, comSaude = false;
    final tel = TextEditingController(text: repo.telefoneTutor);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(18, 18, 18, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('📄 O que vai no PDF?',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: comFoto, onChanged: (b) => setS(() => comFoto = b),
                title: const Text('Foto do pet', style: TextStyle(fontSize: 17))),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: comDetalhes,
                onChanged: (b) => setS(() => comDetalhes = b),
                title: const Text('Microchip, porte e saúde', style: TextStyle(fontSize: 17))),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: comSaude, onChanged: (b) => setS(() => comSaude = b),
                title: const Text('Consultas, exames e receitas', style: TextStyle(fontSize: 17)),
                subtitle: const Text('Bom para levar ao veterinário')),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: comContato,
                onChanged: (b) => setS(() => comContato = b),
                title: const Text('Contato do tutor', style: TextStyle(fontSize: 17)),
                subtitle: const Text('Bom para hotel e creche')),
            if (comContato)
              TextField(controller: tel, keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Seu telefone')),
            const SizedBox(height: 12),
            BotaoGrande('Gerar e enviar', aoApertar: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    if (comContato) repo.guardarTelefoneTutor(tel.text.trim());
    setState(() => _gerandoPdf = true);
    try {
      final registros = comSaude ? await repo.registrosSaude(pet.id).first : const <Map<String, dynamic>>[];
      await PdfServico.enviarCarteirinha(pet, vacinas,
          locais: _locais,
          comFoto: comFoto,
          comDetalhes: comDetalhes,
          contato: comContato ? [estado.nomeUsuario, tel.text.trim()].where((e) => e.isNotEmpty).join(' · ') : null,
          registros: registros);
    } finally {
      if (mounted) setState(() => _gerandoPdf = false);
    }
  }
}

class _LinhaVacina extends StatelessWidget {
  final Vacina v;
  final VoidCallback aoTocar;
  const _LinhaVacina(this.v, {required this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final st = v.status();
    final (cor, simbolo, detalhe) = switch (st) {
      StatusVacina.emDia when v.dataAplicada != null =>
        (Cores.verdeOk, '✓', 'Tomou em ${_fmt.format(v.dataAplicada!)}'),
      StatusVacina.emDia => (Cores.verdeOk, '✓', 'Previsto: ${_fmt.format(v.dataPrevista!)}'),
      StatusVacina.proxima =>
        (Cores.amarelo, '!', 'Chegando: ${_fmt.format(v.dataPrevista!)} · toque quando tomar'),
      StatusVacina.atrasada =>
        (Cores.vermelho, '!', 'Atrasada desde ${_fmt.format(v.dataPrevista!)} · toque quando tomar'),
      StatusVacina.informar =>
        (Cores.amarelo, '?', 'Toque para informar a data da última dose'),
      StatusVacina.opcional => (Colors.grey, '–', 'O veterinário decide'),
    };
    return Material(
      color: Cores.branco,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: cor,
              child: Text(simbolo,
                  style: const TextStyle(color: Cores.branco, fontSize: 18, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text('${v.nome} · ${v.dose}',
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                  ),
                  if (v.opcional) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                          color: const Color(0xFFFFF3E6), borderRadius: BorderRadius.circular(8)),
                      child: const Text('opcional',
                          style: TextStyle(fontSize: 12, color: Color(0xFFB55400), fontWeight: FontWeight.w800)),
                    ),
                  ],
                ]),
                Text(detalhe, style: const TextStyle(fontSize: 14, color: Colors.black54)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
