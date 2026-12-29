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
import 'veterinarios_tela.dart';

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

  Future<void> _excluirConta() async {
    final texto = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Excluir sua conta?'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(
                  'Vamos apagar PARA SEMPRE:\n• seus pets, vacinas e carteirinhas\n• lembretes e fotos\n• seus dados de login\n\n'
                  'Pets da família que são de outra pessoa continuam com ela.',
                  style: TextStyle(fontSize: 16)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFF8E1), borderRadius: BorderRadius.circular(12)),
                child: const Text('Se você assina o Plus, cancele também no Google Play → Assinaturas.',
                    style: TextStyle(fontSize: 14)),
              ),
              const SizedBox(height: 12),
              const Text('Para confirmar, digite EXCLUIR', style: TextStyle(fontSize: 14)),
              TextField(
                controller: texto,
                textCapitalization: TextCapitalization.characters,
                onChanged: (_) => setD(() {}),
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Cores.vermelho),
                onPressed: texto.text.trim().toUpperCase() == 'EXCLUIR'
                    ? () => Navigator.pop(ctx, true)
                    : null,
                child: const Text('Excluir')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      await repo.excluirConta();
      if (!mounted) return;
      Navigator.popUntil(context, (r) => r.isFirst);
      await AuthServico().sair();
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      avisar(context, motivoErro(e, 'excluir a conta'), erro: true);
    }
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
            leading: const Text('👩‍⚕️', style: TextStyle(fontSize: 26)),
            title: const Text('Meus veterinários', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: const Text('Cadastre uma vez e use nas consultas'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const VeterinariosTela())),
          )),
          _card(ListTile(
            leading: const Text('⭐', style: TextStyle(fontSize: 26)),
            title: const Text('Avaliar o Pet em Dia', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            subtitle: const Text('Leva 10 segundos e ajuda muito 🐾'),
            trailing: const Icon(Icons.chevron_right),
            onTap: repo.abrirAvaliacao,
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
          StreamBuilder<Map<String, dynamic>>(
            stream: repo.usuario(),
            builder: (context, snap) => _card(SwitchListTile(
              secondary: const Text('🏷️', style: TextStyle(fontSize: 26)),
              title: const Text('Promoções perto de mim',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              subtitle: Text(estado.plus
                  ? 'Até 1 aviso por semana de parceiros a até 10 km'
                  : '🔒 Do Plus · avisos de parceiros a até 10 km'),
              value: estado.plus && snap.data?['avisos_promo'] != false,
              activeThumbColor: Cores.laranja,
              onChanged: (v) async {
                if (!estado.plus) {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const PlusTela()));
                  return;
                }
                try {
                  await repo.mudarAvisosPromo(v);
                } catch (e) {
                  if (context.mounted) avisar(context, motivoErro(e, 'mudar o aviso'), erro: true);
                }
              },
            )),
          ),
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
          _card(ListTile(
            leading: const Text('📄', style: TextStyle(fontSize: 26)),
            title: const Text('Política de privacidade',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => launchUrl(Uri.parse(urlPrivacidade), mode: LaunchMode.externalApplication),
          )),
          const SizedBox(height: 10),
          BotaoGrande('Sair da conta', cor: Cores.vermelho, contorno: true, aoApertar: _sair),
          const SizedBox(height: 24),
          Center(
            child: TextButton(
              onPressed: _excluirConta,
              child: const Text('Excluir minha conta',
                  style: TextStyle(
                      fontSize: 16, color: Cores.vermelho, fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline, decorationColor: Cores.vermelho)),
            ),
          ),
          const Center(
              child: Text('Versão $versaoApp', style: TextStyle(fontSize: 13, color: Colors.black45))),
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
