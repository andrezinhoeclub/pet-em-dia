import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/pet.dart';
import '../servicos/estado_app.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/familia_pausada.dart';
import 'adicionar_pet_tela.dart';
import 'configuracoes_tela.dart';
import 'editar_pet_tela.dart';
import 'estoque_tela.dart';
import 'memorias_tela.dart';
import 'peso_tela.dart';
import 'qr_perdido_tela.dart';
import 'saude_tela.dart';
import 'sintomas_tela.dart';
import 'plus_tela.dart';

/// TELA 2 — Meus Pets.
class MeusPetsTela extends StatelessWidget {
  final List<Pet> pets;
  final List<Pet> guardados; // faleceram ou foram doados
  final VoidCallback aoEscolher;
  const MeusPetsTela(
      {super.key, required this.pets, this.guardados = const [], required this.aoEscolher});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: estado,
      builder: (context, _) {
        final ativo = pets.firstWhere((p) => p.id == estado.petAtivoId,
            orElse: () => pets.first);
        return Scaffold(
          appBar: AppBar(title: const Text('Meus Pets'), actions: [
            IconButton(
              tooltip: 'Configurações',
              icon: const Icon(Icons.settings, size: 28),
              onPressed: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const ConfiguracoesTela())),
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            const AvisoFamiliaPausada(),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.9,
              children: [
                for (final p in pets)
                  _CardPet(
                    pet: p,
                    ativo: p.id == ativo.id,
                    aoTocar: () {
                      estado.escolherPet(p.id); // troca com 1 toque
                      aoEscolher();
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _CuidadosDoPet(pet: ativo),
            const SizedBox(height: 12),
            BotaoGrande('+ Adicionar Pet', aoApertar: () {
              if (!estado.plus && pets.length >= Limites.petsGratis) {
                Navigator.push(
                    context, MaterialPageRoute(builder: (_) => const PlusTela()));
                return;
              }
              Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const AdicionarPetTela()));
            }),
            const SizedBox(height: 18),
            _Familia(pet: ativo),
            const SizedBox(height: 14),
            if (guardados.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(top: 6, bottom: 8),
                child: Text('🌈 Pets que partiram',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ),
              for (final p in guardados)
                Card(
                  child: ListTile(
                    leading: Opacity(opacity: 0.7, child: FotoPet(p, tamanho: 48)),
                    title: Text(p.nome, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                    subtitle: Text(p.status == 'faleceu' ? 'Faleceu · histórico guardado' : 'Doado · histórico guardado'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => EditarPetTela(pet: p))),
                  ),
                ),
              const SizedBox(height: 14),
            ],
            if (!estado.plus)
              BotaoGrande('Conhecer o Pet em Dia Plus',
                  icone: Icons.star_rounded,
                  cor: Cores.verde,
                  aoApertar: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const PlusTela()))),
          ]),
        );
      },
    );
  }
}

class _CardPet extends StatelessWidget {
  final Pet pet;
  final bool ativo;
  final VoidCallback aoTocar;
  const _CardPet({required this.pet, required this.ativo, required this.aoTocar});

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.branco,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: aoTocar,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: ativo ? Cores.laranja : Colors.transparent, width: 3),
            ),
            padding: const EdgeInsets.all(10),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              FotoPet(pet, tamanho: 96),
              const SizedBox(height: 8),
              Text(pet.nome,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  overflow: TextOverflow.ellipsis),
              Text(ativo ? '${pet.ehCachorro ? 'Cachorro' : 'Gato'} · ativo'
                  : (pet.ehCachorro ? 'Cachorro' : 'Gata/Gato'),
                  style: const TextStyle(fontSize: 14, color: Colors.black54)),
            ]),
          ),
        ),
      );
}

/// Família: ordem da cascata de avisos e convite.
class _Familia extends StatelessWidget {
  final Pet pet;
  const _Familia({required this.pet});

  @override
  Widget build(BuildContext context) {
    final fam = [...pet.familia];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Família ${pet.doNome}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const Text('Se ninguém apertar "Já cuidei" em 30 min, avisamos o próximo da lista.',
              style: TextStyle(fontSize: 15, color: Colors.black54)),
          if (!estado.plus && fam.length > 1 && pet.donoUid == repo.uid)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(14)),
              child: const Text(
                  '🧊 Família pausada: seu Plus venceu, então eles não veem o pet nem recebem avisos. '
                  'Renove o Plus e tudo volta na hora.',
                  style: TextStyle(fontSize: 15, color: Color(0xFF0D47A1), fontWeight: FontWeight.w700)),
            ),
          const SizedBox(height: 8),
          for (var i = 0; i < fam.length; i++)
            ListTile(
              key: ValueKey(fam[i].uid),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: Cores.laranja,
                child: Text('${i + 1}',
                    style: const TextStyle(color: Cores.branco, fontWeight: FontWeight.w900)),
              ),
              title: Text(
                  '${fam[i].nome.isEmpty ? 'Sem nome' : fam[i].nome}'
                  '${fam[i].uid == repo.uid ? ' (você)' : ''}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              trailing: _menu(context, fam, i),
            ),
          const SizedBox(height: 10),
          BotaoGrande('Compartilhar com a família',
              cor: Cores.verde, contorno: true, aoApertar: () => _convidar(context)),
        ]),
      ),
    );
  }

  /// Menu ⋮ de cada pessoa: mudar a ordem e remover/sair.
  Widget? _menu(BuildContext context, List<MembroFamilia> fam, int i) {
    final souDono = pet.donoUid == repo.uid;
    final eu = fam[i].uid == repo.uid;
    final ehDono = fam[i].uid == pet.donoUid;
    final podeOrdenar = estado.plus && fam.length > 1;
    final podeRemover = souDono && !ehDono;
    final podeSair = eu && !ehDono;
    if (!podeOrdenar && !podeRemover && !podeSair) return null;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 30),
      onSelected: (acao) => _acao(context, fam, i, acao),
      itemBuilder: (_) => [
        if (podeOrdenar && i > 0)
          const PopupMenuItem(value: 'subir', child: Text('⬆️  Subir na lista', style: TextStyle(fontSize: 17))),
        if (podeOrdenar && i < fam.length - 1)
          const PopupMenuItem(value: 'descer', child: Text('⬇️  Descer na lista', style: TextStyle(fontSize: 17))),
        if (podeRemover)
          const PopupMenuItem(
              value: 'remover',
              child: Text('🗑️  Remover da família',
                  style: TextStyle(fontSize: 17, color: Cores.vermelho, fontWeight: FontWeight.w800))),
        if (podeSair)
          const PopupMenuItem(
              value: 'sair',
              child: Text('🚪  Sair da família',
                  style: TextStyle(fontSize: 17, color: Cores.vermelho, fontWeight: FontWeight.w800))),
      ],
    );
  }

  Future<void> _acao(BuildContext context, List<MembroFamilia> fam, int i, String acao) async {
    if (acao == 'subir' || acao == 'descer') {
      final para = acao == 'subir' ? i - 1 : i + 1;
      final m = fam.removeAt(i);
      fam.insert(para, m);
      await repo.salvarOrdemFamilia(pet.id, fam);
      return;
    }
    final nome = fam[i].nome.isEmpty ? 'essa pessoa' : fam[i].nome;
    final sair = acao == 'sair';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(sair ? 'Sair da família ${pet.doNome}?' : 'Remover $nome?'),
        content: Text(
            sair
                ? 'Você não vai mais ver ${pet.oNome} nem receber os avisos ${pet.dele}. Para voltar, precisa de um código novo.'
                : '$nome não vai mais ver ${pet.oNome} nem receber os avisos ${pet.dele}.',
            style: const TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Cores.vermelho),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(sair ? 'Sair' : 'Remover')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.removerFamiliar(pet.id, fam[i].uid);
      await repo.recarregarPets();
      if (context.mounted) avisar(context, sair ? 'Você saiu da família.' : '$nome foi removido(a).');
    } catch (e) {
      if (context.mounted) avisar(context, motivoErro(e, 'remover'), erro: true);
    }
  }

  Future<void> _convidar(BuildContext context) async {
    if (!estado.plus) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
      return;
    }
    final codigo = await repo.criarConvite(pet.id);
    await Share.share(
        'Vem cuidar ${pet.doNome} comigo no app Pet em Dia! 🐾\n'
        'Baixe o app, entre com o Google e, na tela "Como você quer começar?", '
        'digite o código: $codigo\n'
        '(Se já usa o app: ⚙️ Configurações → "Recebi um código da família")');
  }
}

/// "Cuidados do Thor": tudo do pet escolhido num lugar só.
class _CuidadosDoPet extends StatelessWidget {
  final Pet pet;
  const _CuidadosDoPet({required this.pet});

  @override
  Widget build(BuildContext context) {
    final itens = <(String, String, String, bool, Widget Function())>[
      ('⚖️', 'Peso', pet.pesoKg > 0 ? '${pet.pesoKg.toStringAsFixed(1).replaceAll('.', ',')} kg' : '', true,
          () => PesoTela(pet: pet)),
      ('🩺', 'Consultas, exames e documentos', '', true, () => SaudeTela(pet: pet)),
      ('🤒', 'Diário de saúde', '', true, () => SintomasTela(pet: pet)),
      ('📦', 'Estoque e gastos', '', true, () => EstoqueTela(pet: pet)),
      ('📅', 'Memórias e viagem', '', true, () => MemoriasTela(pet: pet)),
      ('🏷️', 'Plaquinha QR', '', false, () => QrPerdidoTela(pet: pet)),
      ('✏️', 'Editar ${pet.nome}', '', false, () => EditarPetTela(pet: pet)),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: BoxDecoration(color: Cores.branco, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Cuidados ${pet.doNome}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Cores.verde)),
        for (final i in itens)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Text(i.$1, style: const TextStyle(fontSize: 24)),
            title: Text(i.$2, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (i.$4 && !estado.plus)
                const Text('🔒 Plus', style: TextStyle(fontSize: 13, color: Colors.black45))
              else if (i.$3.isNotEmpty)
                Text(i.$3, style: const TextStyle(fontSize: 15, color: Colors.black54)),
              const Icon(Icons.chevron_right),
            ]),
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => (i.$4 && !estado.plus) ? const PlusTela() : i.$5())),
          ),
      ]),
    );
  }
}
