import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/pet.dart';
import '../servicos/estado_app.dart';
import '../servicos/pdf_servico.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'plus_tela.dart';

/// TELA 6 — QR de Perdido (Plus).
/// Quem escaneia abre uma página do Pet em Dia e manda mensagem.
/// O tutor recebe no celular — o número dele NUNCA aparece para quem achou.
class QrPerdidoTela extends StatelessWidget {
  final Pet pet;
  const QrPerdidoTela({super.key, required this.pet});

  @override
  Widget build(BuildContext context) {
    final url = urlDoQr(pet.qrId ?? '');
    return Scaffold(
      appBar: AppBar(title: Text('Plaquinha do ${pet.nome}')),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(20), children: [
          Center(child: FotoPet(pet, tamanho: 110)),
          const SizedBox(height: 12),
          const Text('Se me achar, me devolve?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: Cores.verde)),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                  color: Cores.branco, borderRadius: BorderRadius.circular(24)),
              child: estado.plus
                  ? QrImageView(
                      data: url,
                      size: 240,
                      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Cores.verde),
                      dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square, color: Cores.verde),
                    )
                  : const SizedBox(
                      width: 240,
                      height: 240,
                      child: Center(
                        child: Text('🔒\nQR de perdido\né do Plus',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 10),
          const Text('Quem escanear manda mensagem pra você\nsem ver o seu número.',
              textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Colors.black54)),
          const SizedBox(height: 20),
          if (!estado.plus)
            BotaoGrande('Assinar o Plus',
                aoApertar: () => Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const PlusTela())))
          else ...[
            BotaoGrande('Gerar plaquinha', aoApertar: () => _pedirPlaquinha(context)),
            const SizedBox(height: 12),
            BotaoGrande('Imprimir em casa',
                icone: Icons.print,
                cor: Cores.verde,
                contorno: true,
                aoApertar: () => PdfServico.imprimirPlaquinhas(pet)),
          ],
        ]),
      ),
    );
  }

  void _pedirPlaquinha(BuildContext context) => showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Plaquinha de verdade 🏷️',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
              const SizedBox(height: 8),
              const Text(
                  'Plaquinha resistente com o QR do seu pet, pronta para pendurar na coleira. '
                  'Entregamos em Pinhais e Curitiba.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17)),
              const SizedBox(height: 12),
              const Text(precoPlaquinha,
                  style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: Cores.verdeOk)),
              const SizedBox(height: 16),
              BotaoGrande('Pedir pelo WhatsApp', cor: Cores.verdeOk, aoApertar: () {
                final msg = Uri.encodeComponent(
                    'Oi! Quero a plaquinha QR do ${pet.nome} (código ${pet.qrId}).');
                launchUrl(Uri.parse('https://wa.me/$whatsappPetEmDia?text=$msg'),
                    mode: LaunchMode.externalApplication);
              }),
              const SizedBox(height: 10),
              BotaoGrande('Prefiro imprimir em casa',
                  cor: Cores.verde,
                  contorno: true,
                  aoApertar: () {
                    Navigator.pop(ctx);
                    PdfServico.imprimirPlaquinhas(pet);
                  }),
            ]),
          ),
        ),
      );
}
