import 'package:flutter/material.dart';

import '../servicos/repositorio.dart';

/// Para quem foi convidado: "Família pausada — o Plus do dono venceu".
/// Some sozinho quando o dono renova.
class AvisoFamiliaPausada extends StatelessWidget {
  const AvisoFamiliaPausada({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<(String, String)>>(
      future: repo.familiasPausadas(),
      builder: (context, snap) {
        final lista = snap.data ?? const [];
        if (lista.isEmpty) return const SizedBox.shrink();
        final pets = lista.map((e) => e.$1).toSet().join(', ');
        final donos = lista.map((e) => e.$2).toSet().join(', ');
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFFE3F2FD),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF90CAF9), width: 2),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('🧊 Família pausada',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Color(0xFF0D47A1))),
            const SizedBox(height: 6),
            Text(
                'O Plus de $donos venceu, então $pets está pausado para a família. '
                'Nada foi apagado: assim que renovar, você volta a ver e cuidar junto.',
                style: const TextStyle(fontSize: 16, color: Color(0xFF0D47A1))),
          ]),
        );
      },
    );
  }
}
