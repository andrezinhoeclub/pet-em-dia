import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'descontos_tela.dart';
import 'plus_tela.dart';

/// TELA 5 — Lembretes e Estoque.
class LembretesTela extends StatelessWidget {
  final Pet pet;
  const LembretesTela({super.key, required this.pet});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Lembretes do ${pet.nome}')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: Cores.laranja,
        foregroundColor: Cores.branco,
        onPressed: () => _novo(context),
        icon: const Icon(Icons.add, size: 28),
        label: const Text('Novo lembrete',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<List<Lembrete>>(
        stream: repo.lembretes(pet.id),
        builder: (context, sl) => StreamBuilder<List<Vacina>>(
          stream: repo.vacinas(pet.id),
          builder: (context, sv) {
            final lembretes = sl.data ?? [];
            final proximaVacina = (sv.data ?? [])
                .where((v) => v.dataAplicada == null && v.dataPrevista != null)
                .toList()
              ..sort((a, b) => a.dataPrevista!.compareTo(b.dataPrevista!));

            if (lembretes.isEmpty && proximaVacina.isEmpty) {
              return const Vazio('⏰', 'Nenhum lembrete ainda.\nToque em "Novo lembrete".');
            }
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
              for (final l in lembretes) ...[
                GestureDetector(
                  onLongPress: () => _apagar(context, l),
                  child: _CardLembrete(pet: pet, l: l),
                ),
                const SizedBox(height: 12),
              ],
              if (proximaVacina.isNotEmpty)
                _linhaSimples('💉', 'Vacina ${_emDias(proximaVacina.first.dataPrevista!)}',
                    '${proximaVacina.first.nome} · ${proximaVacina.first.dose}'),
              const SizedBox(height: 8),
              const Text('Dica: segure o dedo num lembrete para apagar.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: Colors.black45)),
            ]);
          },
        ),
      ),
    );
  }

  Future<void> _apagar(BuildContext context, Lembrete l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Apagar "${l.titulo}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Não')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Cores.vermelho),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Apagar')),
        ],
      ),
    );
    if (ok == true) {
      await repo.apagarLembrete(pet.id, l.id);
      Notificacoes.sincronizar();
    }
  }

  void _novo(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (_) => _FormLembrete(pet: pet),
      );
}

String _emDias(DateTime d, {String atrasado = 'atrasada'}) {
  final h = DateTime.now();
  final n = DateTime(d.year, d.month, d.day).difference(DateTime(h.year, h.month, h.day)).inDays;
  if (n < 0) return atrasado;
  if (n == 0) return 'hoje';
  if (n == 1) return 'amanhã';
  return 'em $n dias';
}

Widget _linhaSimples(String emoji, String titulo, String sub) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(children: [
          Text(emoji, style: const TextStyle(fontSize: 32)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(titulo, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
              Text(sub, style: const TextStyle(fontSize: 15, color: Colors.black54)),
            ]),
          ),
        ]),
      ),
    );

class _CardLembrete extends StatelessWidget {
  final Pet pet;
  final Lembrete l;
  const _CardLembrete({required this.pet, required this.l});

  @override
  Widget build(BuildContext context) {
    switch (l.tipo) {
      case TipoLembrete.remedio:
        final proximo = pet.familia.length > 1 ? pet.familia[1].nome : null;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('💊 ${l.titulo} · ${l.horario ?? ''}',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              Text(
                  l.jaDeuHoje
                      ? '${l.ultimaConfirmacaoPor ?? 'Alguém'} cuidou hoje às '
                          '${DateFormat('HH:mm').format(l.ultimaConfirmacao!)}'
                      : proximo != null
                          ? 'Se ninguém marcar em 30 min, avisa $proximo'
                          : 'Adicione a família para avisar alguém se esquecer',
                  style: const TextStyle(fontSize: 15, color: Colors.black54)),
              const SizedBox(height: 12),
              l.jaDeuHoje
                  ? const BotaoGrande('Já cuidaram hoje ✔', cor: Cores.verdeOk)
                  : BotaoGrande('Já cuidei 🐾', altura: 72, aoApertar: () async {
                      await repo.jaDei(pet.id, l, estado.nomeUsuario);
                      if (context.mounted) avisar(context, 'Anotado! 💚');
                    }),
            ]),
          ),
        );

      case TipoLembrete.racao:
        final dias = l.diasDeRacao ?? 0;
        final frac = l.fracaoRacao ?? 0;
        final cor = dias <= 0
            ? Cores.vermelho
            : dias <= 4
                ? Cores.amarelo
                : Cores.verdeOk;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(dias <= 0 ? '🥣 Ração acabou' : '🥣 Ração acaba em $dias dias',
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                    value: frac, minHeight: 14, color: cor, backgroundColor: const Color(0xFFEEEEEE)),
              ),
              const SizedBox(height: 12),
              BotaoGrande('Pedir agora', cor: Cores.verde, aoApertar: () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const DescontosTela(filtro: 'ração')));
              }),
              TextButton(
                onPressed: () async {
                  await repo.novoPacote(pet.id, l);
                  Notificacoes.sincronizar();
                },
                child: const Text('Abri um pacote novo', style: TextStyle(fontSize: 17)),
              ),
            ]),
          ),
        );

      default:
        final quando = l.proximaData == null ? '' : _emDias(l.proximaData!, atrasado: 'atrasado');
        final titulo = l.tipo == TipoLembrete.outro ? l.titulo : l.tipo.rotulo;
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              Text(l.tipo.emoji, style: const TextStyle(fontSize: 32)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('$titulo $quando',
                      style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: quando == 'atrasado' ? Cores.vermelho : null)),
                  if (l.proximaData != null)
                    Text(DateFormat("EEEE, dd/MM", 'pt_BR').format(l.proximaData!),
                        style: const TextStyle(fontSize: 15, color: Colors.black54)),
                ]),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Cores.laranja,
                    minimumSize: const Size(90, 54),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                onPressed: () async {
                  await repo.jaDei(pet.id, l, estado.nomeUsuario);
                  Notificacoes.sincronizar();
                },
                child: const Text('Feito ✔', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        );
    }
  }
}

/// Formulário de novo lembrete.
class _FormLembrete extends StatefulWidget {
  final Pet pet;
  const _FormLembrete({required this.pet});
  @override
  State<_FormLembrete> createState() => _FormLembreteState();
}

class _FormLembreteState extends State<_FormLembrete> {
  TipoLembrete _tipo = TipoLembrete.remedio;
  final _titulo = TextEditingController();
  TimeOfDay _hora = const TimeOfDay(hour: 8, minute: 0);
  DateTime _data = DateTime.now();
  final _intervalo = TextEditingController(text: '90');
  final _pacote = TextEditingController(text: '10');
  final _gramas = TextEditingController(text: '200');
  bool _salvando = false;

  static const _intervalos = {
    TipoLembrete.vermifugo: '90',
    TipoLembrete.antipulgas: '30',
    TipoLembrete.banho: '15',
    TipoLembrete.outro: '30',
  };

  Future<void> _salvar() async {
    final nav = Navigator.of(context);
    if ((_tipo == TipoLembrete.racao) && !estado.plus) {
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => const PlusTela()));
      return;
    }
    final titulo = _titulo.text.trim().isEmpty ? _tipo.rotulo : _titulo.text.trim();
    final hh = _hora.hour.toString().padLeft(2, '0');
    final mm = _hora.minute.toString().padLeft(2, '0');
    final l = switch (_tipo) {
      TipoLembrete.remedio =>
        Lembrete(id: '', tipo: _tipo, titulo: titulo, horario: '$hh:$mm'),
      TipoLembrete.racao => Lembrete(
          id: '',
          tipo: _tipo,
          titulo: 'Ração',
          pacoteKg: double.tryParse(_pacote.text.replaceAll(',', '.')) ?? 10,
          gramasPorDia: int.tryParse(_gramas.text) ?? 200,
          inicioPacote: DateTime.now()),
      _ => Lembrete(
          id: '',
          tipo: _tipo,
          titulo: titulo,
          proximaData: _data,
          intervaloDias: int.tryParse(_intervalo.text)),
    };
    setState(() => _salvando = true);
    try {
      await repo.salvarLembrete(widget.pet.id, l);
      Notificacoes.sincronizar();
      if (mounted) Navigator.pop(context);
    } on LimitePlano catch (e) {
      if (!mounted) return;
      avisar(context, e.mensagem, erro: true);
      nav.pop();
      nav.push(MaterialPageRoute(builder: (_) => const PlusTela()));
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tipos = [
      TipoLembrete.remedio,
      TipoLembrete.vermifugo,
      TipoLembrete.antipulgas,
      TipoLembrete.racao,
      TipoLembrete.banho,
      TipoLembrete.outro,
    ];
    return Padding(
      padding: EdgeInsets.only(
          left: 20, right: 20, top: 20, bottom: MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          const Text('Novo lembrete',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in tipos)
              ChoiceChip(
                label: Text('${t.emoji} ${t.rotulo}', style: const TextStyle(fontSize: 17)),
                selected: _tipo == t,
                selectedColor: const Color(0xFFFFE7D1),
                onSelected: (_) => setState(() {
                  _tipo = t;
                  _intervalo.text = _intervalos[t] ?? _intervalo.text;
                }),
              ),
          ]),
          const SizedBox(height: 14),
          if (_tipo == TipoLembrete.remedio || _tipo == TipoLembrete.outro) ...[
            TextField(
              controller: _titulo,
              style: const TextStyle(fontSize: 19),
              decoration: InputDecoration(
                  hintText: _tipo == TipoLembrete.remedio ? 'Nome do remédio' : 'O que lembrar?'),
            ),
            const SizedBox(height: 12),
          ],
          if (_tipo == TipoLembrete.remedio)
            BotaoGrande('Horário: ${_hora.format(context)}',
                cor: Cores.verde,
                contorno: true,
                aoApertar: () async {
                  final t = await showTimePicker(context: context, initialTime: _hora);
                  if (t != null) setState(() => _hora = t);
                })
          else if (_tipo == TipoLembrete.racao) ...[
            TextField(
                controller: _pacote,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(labelText: 'Tamanho do pacote (kg)')),
            const SizedBox(height: 12),
            TextField(
                controller: _gramas,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(
                    labelText: 'Quanto come por dia (gramas)',
                    helperText: 'Veja a tabela atrás do pacote')),
          ] else ...[
            BotaoGrande('Próxima vez: ${DateFormat('dd/MM/yyyy').format(_data)}',
                cor: Cores.verde,
                contorno: true,
                aoApertar: () async {
                  final d = await showDatePicker(
                      context: context,
                      initialDate: _data,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 730)));
                  if (d != null) setState(() => _data = d);
                }),
            const SizedBox(height: 12),
            TextField(
                controller: _intervalo,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 19),
                decoration: const InputDecoration(
                    labelText: 'Repetir a cada quantos dias?',
                    helperText: 'Siga a orientação do veterinário ou da caixa')),
          ],
          const SizedBox(height: 18),
          BotaoGrande('Salvar lembrete', carregando: _salvando, aoApertar: _salvar),
        ]),
      ),
    );
  }
}
