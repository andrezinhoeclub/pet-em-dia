import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../servicos/auth_servico.dart';
import '../servicos/estado_app.dart';
import '../servicos/notificacoes.dart';
import '../servicos/repositorio.dart';
import '../servicos/seguranca.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'indicar_lugar_tela.dart';
import 'plus_tela.dart';

/// Configurações: conta, plano, digital, avisos, código da família, suporte, sair.
class ConfiguracoesTela extends StatefulWidget {
  const ConfiguracoesTela({super.key});
  @override
  State<ConfiguracoesTela> createState() => _ConfiguracoesTelaState();
}

class _ConfiguracoesTelaState extends State<ConfiguracoesTela> {
  bool _digital = Seguranca.digitalLigada;
  bool? _temDigital;

  @override
  void initState() {
    super.initState();
    Seguranca.disponivel().then((v) {
      if (mounted) setState(() => _temDigital = v);
    });
  }

  Future<void> _mudarDigital(bool v) async {
    if (v && !await Seguranca.confirmar('Confirme sua digital para ligar')) return;
    await Seguranca.ligarDigital(v);
    setState(() => _digital = v);
    if (mounted) avisar(context, v ? 'Digital ligada! 🔒' : 'Digital desligada.');
  }

  Future<void> _codigoFamilia() async {
    final codigo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Código da família'),
        content: TextField(
          controller: codigo,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          style: const TextStyle(fontSize: 26, letterSpacing: 6, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(hintText: 'ABC123', counterText: ''),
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
      await repo.recarregarPets();
      if (mounted) avisar(context, 'Pronto! Agora você recebe os avisos do pet. 💚');
    } catch (_) {
      if (mounted) avisar(context, 'Código inválido ou vencido.', erro: true);
    }
  }

  Future<void> _sair() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sair da conta?'),
        content: const Text(
            'Na volta é só tocar em "Entrar com Google" que a mesma conta já aparece. '
            'Seus pets ficam guardados.',
            style: TextStyle(fontSize: 17)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ficar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Cores.vermelho),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sair')),
        ],
      ),
    );
    if (ok != true) return;
    if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    await AuthServico().sair();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final fmt = DateFormat('dd/MM/yyyy');
    return Scaffold(
      appBar: AppBar(title: const Text('Configurações')),
      body: ListenableBuilder(
        listenable: estado,
        builder: (context, _) => ListView(padding: const EdgeInsets.all(16), children: [
          _card(ListTile(
            leading: const CircleAvatar(
                radius: 24, backgroundColor: Color(0xFFFFE7D1), child: Text('👤', style: TextStyle(fontSize: 22))),
            title: Text(estado.nomeUsuario.isEmpty ? 'Minha conta' : estado.nomeUsuario,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
            subtitle: Text(user?.email ?? '', style: const TextStyle(fontSize: 15)),
          )),
          _card(ListTile(
            leading: const Text('⭐', style: TextStyle(fontSize: 26)),
            title: const Text('Meu plano', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: Text(
                !estado.plus
                    ? 'Grátis'
                    : !estado.plusProprio && estado.ganhouDe != null
                        ? 'Plus 🎁 presente de ${estado.ganhouDe} (enquanto o Plus dele estiver ativo)'
                        : [
                            estado.planoAte == null ? 'Plus (sem prazo)' : 'Plus até ${fmt.format(estado.planoAte!)}',
                            if (estado.podeDividir)
                              estado.divididoCom != null
                                  ? '⭐ Vale também para ${estado.divididoCom}'
                                  : '⭐ Vale também para o 1º familiar que entrar com o seu código',
                          ].join('\n'),
                style: const TextStyle(fontSize: 15)),
            trailing: estado.plus ? null : const Icon(Icons.chevron_right),
            onTap: estado.plus
                ? null
                : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela())),
          )),
          _card(ListTile(
            leading: const Text('🏪', style: TextStyle(fontSize: 26)),
            title: const Text('Indicar vet ou petshop',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: const Text('Conhece um bom lugar? Indique para entrar no app'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => const IndicarLugarTela())),
          )),
          if (_temDigital == true)
            _card(SwitchListTile(
              secondary: const Icon(Icons.fingerprint, size: 34, color: Cores.verde),
              title: const Text('Entrar com a digital',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              subtitle: const Text('Pede a digital ao abrir o app'),
              value: _digital,
              activeThumbColor: Cores.laranja,
              onChanged: _mudarDigital,
            )),
          _card(ListTile(
            leading: const Text('🔔', style: TextStyle(fontSize: 26)),
            title: const Text('Testar avisos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: const Text('Manda um aviso agora para conferir'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              final ok = await Notificacoes.testar();
              if (context.mounted && !ok) {
                avisar(context,
                    'Os avisos estão bloqueados. Libere em Configurações do celular → Apps → Pet em Dia → Notificações.',
                    erro: true);
              }
            },
          )),
          _card(ListTile(
            leading: const Text('🎟️', style: TextStyle(fontSize: 26)),
            title: const Text('Recebi um código da família',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            trailing: const Icon(Icons.chevron_right),
            onTap: _codigoFamilia,
          )),
          _card(ListTile(
            leading: const Text('💬', style: TextStyle(fontSize: 26)),
            title: const Text('Falar com o Pet em Dia',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: const Text('WhatsApp de suporte'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => launchUrl(
                Uri.parse('https://wa.me/$whatsappPetEmDia?text=${Uri.encodeComponent('Oi! Preciso de ajuda com o app Pet em Dia.')}'),
                mode: LaunchMode.externalApplication),
          )),
          const SizedBox(height: 10),
          BotaoGrande('Sair da conta', cor: Cores.vermelho, contorno: true, aoApertar: _sair),
          const SizedBox(height: 20),
        ]),
      ),
    );
  }

  Widget _card(Widget filho) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Card(
            child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: filho)),
      );
}
