import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart' show Color, ValueNotifier;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/lembrete.dart';
import '../models/pet.dart';
import 'repositorio.dart';

/// Avisos do Pet em Dia.
/// 1) Alarme LOCAL: agendado no próprio celular, toca mesmo sem internet.
///    Regra: 7 dias antes, 1 dia antes, no dia e 2 dias depois (se atrasado).
/// 2) PUSH (Firebase): usado para a cascata da família ("ninguém deu o
///    remédio") e para "alguém achou seu pet". Quem envia é a Cloud Function.
class Notificacoes {
  /// Fica true quando o Firebase (só para push) está configurado.
  static bool pushAtivo = false;

  /// Aba que um aviso tocado quer abrir (4 = Parceiros).
  static final abaPedida = ValueNotifier<int?>(null);

  /// Bolinha vermelha do sininho.
  static final naoLidos = ValueNotifier<int>(0);
  static Future<void> contarNaoLidos() async => naoLidos.value = await repo.avisosNaoLidos();
  static final _local = FlutterLocalNotificationsPlugin();
  static const _canal = AndroidNotificationDetails(
    'avisos_pet',
    'Avisos do pet',
    channelDescription: 'Vacina, remédio, vermífugo e ração',
    importance: Importance.max,
    priority: Priority.high,
    color: Color(0xFFFF7A00),
  );
  static const _detalhes = NotificationDetails(
    android: _canal,
    iOS: DarwinNotificationDetails(presentSound: true),
  );

  static Future<void> iniciar() async {
    tzdata.initializeTimeZones();
    try {
      final fuso = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(fuso.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }

    await _local.initialize(settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));

    // Push que chega com o app aberto: mostra como aviso local.
    if (!pushAtivo) return;
    // Tocou no aviso de promoção: abre a aba Parceiros.
    void abrir(RemoteMessage? m) {
      if (m?.data['tipo'] != 'promo') return;
      final ref = '${m!.data['parceiro_id'] ?? ''}';
      if (ref.startsWith('PERDIDO:')) {
        // Alerta de pet perdido de um vizinho: abre a página do pet.
        launchUrl(Uri.parse(urlDoQr(ref.substring(8))), mode: LaunchMode.externalApplication);
      } else {
        abaPedida.value = 4;
      }
    }
    FirebaseMessaging.onMessageOpenedApp.listen(abrir);
    FirebaseMessaging.instance.getInitialMessage().then(abrir);
    FirebaseMessaging.onMessage.listen((msg) {
      sincronizar();
      Future.delayed(const Duration(seconds: 2), contarNaoLidos);
      final n = msg.notification;
      if (n != null) {
        _local.show(
            id: msg.hashCode, title: n.title, body: n.body, notificationDetails: _detalhes);
      }
    });
  }

  /// Já tem permissão?
  static Future<bool> temPermissao() async {
    if (Platform.isAndroid) {
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      return await android?.areNotificationsEnabled() ?? false;
    }
    if (pushAtivo) {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized;
    }
    final ios = _local.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();
    final p = await ios?.checkPermissions();
    return p?.isEnabled ?? false;
  }

  /// Pede permissão (tela "Ativar avisos do Thor").
  static Future<bool> pedirPermissao() async {
    var ok = false;
    if (Platform.isAndroid) {
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      ok = await android?.requestNotificationsPermission() ?? false;
      await android?.requestExactAlarmsPermission();
    } else {
      final ios = _local.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      ok = await ios?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    if (ok) await salvarToken();
    return ok;
  }

  /// Guarda o "endereço" do celular para o servidor mandar push.
  static Future<void> salvarToken() async {
    if (!pushAtivo) return;
    try {
      await FirebaseMessaging.instance.requestPermission();
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await repo.salvarTokenPush(token);
    } catch (_) {}
  }

  /// Manda um aviso na hora, para conferir se está funcionando.
  static Future<bool> testar() async {
    if (!await temPermissao() && !await pedirPermissao()) return false;
    await _local.show(
        id: 999,
        title: 'Pet em Dia 🐾',
        body: 'Os avisos estão funcionando!',
        notificationDetails: _detalhes);
    return true;
  }

  /// Refaz todos os alarmes locais a partir dos dados (também offline,
  /// porque os dados ficam guardados no celular).
  static Future<void> sincronizar() async {
    final dados = await repo.dadosParaAlarmes();
    await _local.cancelAll();
    await _avisoVencimentoPlus();

    for (final (pet, vacinas, lembretes) in dados) {
      if (!pet.ativo) continue; // pet guardado: sem avisos
      for (final v in vacinas) {
        if (v.dataAplicada != null || v.dataPrevista == null) continue;
        await _agendarEvento(
          chave: 'vac-${pet.id}-${v.id}',
          pet: pet,
          oque: 'vacina ${v.nome} (${v.dose})',
          data: v.dataPrevista!,
        );
      }

      for (final l in lembretes) {
        switch (l.tipo) {
          case TipoLembrete.remedio:
            if (l.horario != null) await _agendarDiario(pet, l);
          case TipoLembrete.racao:
            final dias = l.diasDeRacao;
            if (dias != null) {
              final quando = DateTime.now().add(Duration(days: (dias - 4).clamp(0, 999)));
              await _agendar(
                id: _id('rac-${pet.id}-${l.id}'),
                titulo: 'Ração ${pet.doNome} acabando',
                corpo: 'Faltam uns 4 dias de ração. Que tal pedir agora?',
                quando: DateTime(quando.year, quando.month, quando.day, 10),
              );
            }
          default:
            if (l.proximaData != null) {
              await _agendarEvento(
                chave: 'lem-${pet.id}-${l.id}',
                pet: pet,
                oque: l.tipo.rotulo.toLowerCase(),
                data: l.proximaData!,
              );
            }
        }
      }
    }
  }

  /// Plus de pagamento único: avisa 3 dias antes de vencer, às 10h.
  static Future<void> _avisoVencimentoPlus() async {
    final fim = repo.fimDoTeste;
    if (fim != null) {
      final f = fim.toLocal();
      final d = f.subtract(const Duration(days: 2));
      await _agendar(
        id: _id('plus-teste-2d'),
        titulo: 'Seu Plus grátis acaba em 2 dias 🎁',
        corpo: 'Gostou? Escolha um plano para continuar com tudo liberado.',
        quando: DateTime(d.year, d.month, d.day, 10),
      );
      await _agendar(
        id: _id('plus-teste-fim'),
        titulo: 'Seu teste do Plus terminou',
        corpo: 'Seus pets e dados continuam salvos 💚 Toque para ver os planos.',
        quando: f.add(const Duration(minutes: 5)),
      );
    }
    final ate = repo.vencimentoAvulso;
    if (ate == null) return;
    final d = ate.toLocal().subtract(const Duration(days: 3));
    await _agendar(
      id: _id('plus-avulso'),
      titulo: 'Seu Plus vence em 3 dias ⭐',
      corpo: 'Quer continuar com tudo liberado? Toque para renovar no app.',
      quando: DateTime(d.year, d.month, d.day, 10),
    );
  }

  /// 7 dias antes, 1 dia antes, no dia, 2 dias depois. Sempre às 9h.
  static Future<void> _agendarEvento({
    required String chave,
    required Pet pet,
    required String oque,
    required DateTime data,
  }) async {
    final dia = DateTime(data.year, data.month, data.day, 9);
    final etapas = <(int, String, String)>[
      (-7, 'Daqui a 7 dias', '${pet.ONome} tem $oque daqui a uma semana.'),
      (-1, 'Amanhã!', 'Amanhã ${pet.oNome} tem $oque.'),
      (0, 'É hoje!', 'Hoje ${pet.oNome} tem $oque.'),
      (2, 'Atrasado', '${pet.ONome} está com $oque atrasado. Marque no app quando fizer.'),
    ];
    for (final (offset, titulo, corpo) in etapas) {
      await _agendar(
        id: _id('$chave$offset'),
        titulo: '$titulo · ${pet.nome}',
        corpo: corpo,
        quando: dia.add(Duration(days: offset)),
      );
    }
  }

  static Future<void> _agendarDiario(Pet pet, Lembrete l) async {
    final p = l.horario!.split(':');
    final agora = tz.TZDateTime.now(tz.local);
    var quando = tz.TZDateTime(tz.local, agora.year, agora.month, agora.day,
        int.parse(p[0]), int.parse(p.length > 1 ? p[1] : '0'));
    if (quando.isBefore(agora)) quando = quando.add(const Duration(days: 1));
    await _local.zonedSchedule(
      id: _id('rem-${l.id}'),
      title: 'Hora do remédio ${pet.doNome} 💊',
      body: '${l.titulo}. Abra o app e aperte "Já cuidei 🐾".',
      scheduledDate: quando,
      notificationDetails: _detalhes,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time, // repete todo dia
    );
  }

  static Future<void> _agendar({
    required int id,
    required String titulo,
    required String corpo,
    required DateTime quando,
  }) async {
    final t = tz.TZDateTime.from(quando, tz.local);
    if (t.isBefore(tz.TZDateTime.now(tz.local))) return;
    await _local.zonedSchedule(
      id: id,
      title: titulo,
      body: corpo,
      scheduledDate: t,
      notificationDetails: _detalhes,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
    );
  }

  static int _id(String s) => s.hashCode & 0x7fffffff;
}
