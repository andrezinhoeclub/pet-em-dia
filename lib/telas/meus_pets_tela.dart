import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/pet.dart';
import '../servicos/auth_servico.dart';
import '../servicos/estado_app.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../servicos/seguranca.dart';
import 'adicionar_pet_tela.dart';
import 'editar_pet_tela.dart';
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
              tooltip: 'Sair',
              icon: const Icon(Icons.logout),
              onPressed: () => _sair(context),
            ),
          ]),
          body: ListView(padding: const EdgeInsets.all(16), children: [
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
            BotaoGrande('Editar ${ativo.nome}',
                icone: Icons.edit,
                cor: Cores.verde,
                contorno: true,
                aoApertar: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => EditarPetTela(pet: ativo)))),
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
            BotaoGrande('Recebi um código da família',
                cor: Cores.verde, contorno: true, aoApertar: () => _entrarComCodigo(context)),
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
            const _CardDigital(),
            const SizedBox(height: 14),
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

  /// Sair da conta: avisa que é melhor só bloquear com a digital.
  Future<void> _sair(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text(
            'Não precisa sair para proteger o app: ligue "Entrar com a digital" '
            'aqui em Pets. Se sair, na volta é só tocar em "Entrar com Google" '
            'que a mesma conta já aparece escolhida.',
            style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ficar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sair')),
        ],
      ),
    );
    if (ok == true) await AuthServico().sair();
  }

  Future<void> _entrarComCodigo(BuildContext context) async {
    final codigo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Código da família'),
        content: TextField(
          controller: codigo,
          textCapitalization: TextCapitalization.characters,
          style: const TextStyle(fontSize: 26, letterSpacing: 6, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(hintText: 'ABC123'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Entrar')),
        ],
      ),
    );
    if (ok != true || codigo.text.trim().isEmpty) return;
    try {
      await repo.entrarNaFamilia(codigo.text, estado.nomeUsuario);
      if (context.mounted) avisar(context, 'Pronto! Agora você recebe os avisos do pet.');
    } catch (e) {
      if (context.mounted) avisar(context, 'Código inválido ou vencido.', erro: true);
    }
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
          Text('Família do ${pet.nome}',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const Text('Se ninguém apertar "Já dei" em 30 min, avisamos o próximo da lista.',
              style: TextStyle(fontSize: 15, color: Colors.black54)),
          const SizedBox(height: 8),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: estado.plus,
            onReorder: (de, para) {
              if (para > de) para--;
              final m = fam.removeAt(de);
              fam.insert(para, m);
              repo.salvarOrdemFamilia(pet.id, fam);
            },
            children: [
              for (var i = 0; i < fam.length; i++)
                ListTile(
                  key: ValueKey(fam[i].uid),
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: Cores.laranja,
                    child: Text('${i + 1}',
                        style: const TextStyle(color: Cores.branco, fontWeight: FontWeight.w900)),
                  ),
                  title: Text(fam[i].nome.isEmpty ? 'Sem nome' : fam[i].nome,
                      style: const TextStyle(fontSize: 18)),
                  trailing: estado.plus ? const Icon(Icons.drag_handle) : null,
                ),
            ],
          ),
          const SizedBox(height: 10),
          BotaoGrande('Compartilhar com a família',
              cor: Cores.verde, contorno: true, aoApertar: () => _convidar(context)),
        ]),
      ),
    );
  }

  Future<void> _convidar(BuildContext context) async {
    if (!estado.plus) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
      return;
    }
    final codigo = await repo.criarConvite(pet.id);
    await Share.share(
        'Vem cuidar do ${pet.nome} comigo no app Pet em Dia! 🐾\n'
        'Baixe o app, entre com seu celular, vá em "Pets" → '
        '"Recebi um código da família" e digite: $codigo');
  }
}


/// Liga/desliga "Entrar com a digital".
class _CardDigital extends StatefulWidget {
  const _CardDigital();
  @override
  State<_CardDigital> createState() => _CardDigitalState();
}

class _CardDigitalState extends State<_CardDigital> {
  bool? _disponivel;
  bool _ligada = Seguranca.digitalLigada;

  @override
  void initState() {
    super.initState();
    Seguranca.disponivel().then((v) {
      if (mounted) setState(() => _disponivel = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_disponivel != true) return const SizedBox.shrink();
    return Card(
      child: SwitchListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        secondary: const Icon(Icons.fingerprint, size: 36, color: Cores.verde),
        title: const Text('Entrar com a digital',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        subtitle: const Text('Pede a digital (ou o rosto) ao abrir o app'),
        value: _ligada,
        activeThumbColor: Cores.laranja,
        onChanged: (v) async {
          // Confirma a digital antes de ligar, para ter certeza que funciona.
          if (v && !await Seguranca.confirmar('Confirme sua digital para ligar')) return;
          await Seguranca.ligarDigital(v);
          setState(() => _ligada = v);
          if (context.mounted) {
            avisar(context, v ? 'Digital ligada! 🔒' : 'Digital desligada.');
          }
        },
      ),
    );
  }
}
