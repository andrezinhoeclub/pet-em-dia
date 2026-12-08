import 'package:flutter/material.dart';

import '../models/pet.dart';
import '../tema.dart';

/// Botão grande, fácil de apertar (mínimo 64 px de altura).
class BotaoGrande extends StatelessWidget {
  final String texto;
  final VoidCallback? aoApertar;
  final Color cor;
  final Color corTexto;
  final IconData? icone;
  final bool contorno;
  final double altura;
  final bool carregando;

  const BotaoGrande(
    this.texto, {
    super.key,
    this.aoApertar,
    this.cor = Cores.laranja,
    this.corTexto = Cores.branco,
    this.icone,
    this.contorno = false,
    this.altura = 64,
    this.carregando = false,
  });

  @override
  Widget build(BuildContext context) {
    final estilo = TextStyle(
        fontSize: altura >= 76 ? 22 : 19,
        fontWeight: FontWeight.w800,
        color: contorno ? cor : corTexto);
    final filho = carregando
        ? SizedBox(
            width: 26,
            height: 26,
            child: CircularProgressIndicator(
                strokeWidth: 3, color: contorno ? cor : corTexto))
        : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icone != null) ...[
              Icon(icone, color: contorno ? cor : corTexto, size: 26),
              const SizedBox(width: 10),
            ],
            Flexible(child: Text(texto, style: estilo, textAlign: TextAlign.center)),
          ]);
    final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
    return SizedBox(
      width: double.infinity,
      height: altura,
      child: contorno
          ? OutlinedButton(
              onPressed: carregando ? null : aoApertar,
              style: OutlinedButton.styleFrom(
                  shape: forma,
                  backgroundColor: Cores.branco,
                  side: BorderSide(color: cor, width: 2)),
              child: filho)
          : ElevatedButton(
              onPressed: carregando ? null : aoApertar,
              style: ElevatedButton.styleFrom(
                  backgroundColor: cor,
                  foregroundColor: corTexto,
                  elevation: 0,
                  shape: forma),
              child: filho),
    );
  }
}

enum NivelStatus { ok, aviso, alerta }

/// Card colorido de status (verde / amarelo / vermelho).
class CardStatus extends StatelessWidget {
  final NivelStatus nivel;
  final String texto;
  final VoidCallback? aoTocar;
  const CardStatus(this.nivel, this.texto, {super.key, this.aoTocar});

  @override
  Widget build(BuildContext context) {
    final (fundo, frente, icone) = switch (nivel) {
      NivelStatus.ok => (Cores.verdeOk, Cores.branco, Icons.check_circle),
      NivelStatus.aviso => (Cores.amarelo, const Color(0xFF3A2A00), Icons.schedule),
      NivelStatus.alerta => (Cores.vermelho, Cores.branco, Icons.warning_rounded),
    };
    return Material(
      color: fundo,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(children: [
            Icon(icone, color: frente, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(texto,
                  style: TextStyle(
                      color: frente, fontSize: 18, fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Foto do pet (ou desenho da espécie, se não tiver foto).
class FotoPet extends StatelessWidget {
  final Pet pet;
  final double tamanho;
  final bool redonda;
  const FotoPet(this.pet, {super.key, this.tamanho = 80, this.redonda = true});

  @override
  Widget build(BuildContext context) {
    final raio = BorderRadius.circular(redonda ? tamanho : 22);
    return ClipRRect(
      borderRadius: raio,
      child: Container(
        width: tamanho,
        height: tamanho,
        color: const Color(0xFFFFE7D1),
        child: pet.fotoUrl != null
            ? Image.network(pet.fotoUrl!, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => _desenho())
            : _desenho(),
      ),
    );
  }

  Widget _desenho() => Center(
      child: Text(pet.ehCachorro ? '🐕' : '🐈',
          style: TextStyle(fontSize: tamanho * 0.55)));
}

/// Logo: pata dentro de um check.
class LogoPetEmDia extends StatelessWidget {
  final double tamanho;
  final bool fundoClaro;
  const LogoPetEmDia({super.key, this.tamanho = 40, this.fundoClaro = true});

  @override
  Widget build(BuildContext context) => CustomPaint(
        size: Size.square(tamanho),
        painter: _LogoPainter(fundoClaro),
      );
}

class _LogoPainter extends CustomPainter {
  final bool fundoClaro;
  _LogoPainter(this.fundoClaro);

  @override
  void paint(Canvas c, Size s) {
    final u = s.width / 64;
    c.drawCircle(Offset(32 * u, 32 * u), 30 * u,
        Paint()..color = fundoClaro ? Cores.branco : Cores.verde);
    final pata = Paint()..color = fundoClaro ? Cores.verde : Cores.branco;
    for (final o in [const Offset(22, 22), const Offset(32, 17), const Offset(42, 22)]) {
      c.drawOval(
          Rect.fromCenter(center: o * u, width: 10 * u, height: 12 * u), pata);
    }
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(20 * u, 27 * u, 24 * u, 17 * u), Radius.circular(9 * u)),
        pata);
    final check = Paint()
      ..color = Cores.laranja
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6 * u
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    c.drawPath(
        Path()
          ..moveTo(38 * u, 46 * u)
          ..lineTo(44 * u, 52 * u)
          ..lineTo(56 * u, 38 * u),
        check);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Mensagem rápida no rodapé.
void avisar(BuildContext context, String msg, {bool erro = false}) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg, style: const TextStyle(fontSize: 17)),
    backgroundColor: erro ? Cores.vermelho : Cores.verde,
    behavior: SnackBarBehavior.floating,
  ));
}

/// Tela vazia amigável.
class Vazio extends StatelessWidget {
  final String emoji;
  final String texto;
  final Widget? acao;
  const Vazio(this.emoji, this.texto, {super.key, this.acao});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(emoji, style: const TextStyle(fontSize: 72)),
            const SizedBox(height: 12),
            Text(texto,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            if (acao != null) ...[const SizedBox(height: 20), acao!],
          ]),
        ),
      );
}
