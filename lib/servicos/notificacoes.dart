import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';

/// Avisos do Pet em Dia.
/// 1) Alarme LOCAL: agendado no próprio celular, toca mesmo sem internet.
///    Regra: 7 dias antes, 1 dia antes, no dia e 2 dias depois (se atrasado).
/// 2) PUSH (Firebase): usado para a cascata da família ("ninguém deu o
///    remédio") e para "alguém achou seu pet". Quem envia é a Cloud Function.
class Notificacoes {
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
      final nome = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(nome));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }

    await _local.initialize(const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    ));

    // Push que chega com o app aberto: mostra como aviso local.
    FirebaseMessaging.onMessage.listen((msg) {
      final n = msg.notification;
      if (n != null) {
        _local.show(msg.hashCode, n.title, n.body, _detalhes);
      }
    });
  }

  /// Já tem permissão?
  static Future<bool> temPermissao() async {
    final s = await FirebaseMessaging.instance.getNotificationSettings();
    return s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
  }

  /// Pede permissão (tela "Ativar avisos do Thor").
  static Future<bool> pedirPermissao() async {
    final s = await FirebaseMessaging.instance
        .requestPermission(alert: true, badge: true, sound: true);
    if (Platform.isAndroid) {
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      await android?.requestExactAlarmsPermission();
    }
    final ok = s.authorizationStatus == AuthorizationStatus.authorized ||
        s.authorizationStatus == AuthorizationStatus.provisional;
    if (ok) await salvarToken();
    return ok;
  }

  /// Guarda o "endereço" do celular para a Cloud Function mandar push.
  static Future<void> salvarToken() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    await FirebaseFirestore.instance.collection('usuarios').doc(uid).set({
      'fcmTokens': FieldValue.arrayUnion([token]),
    }, SetOptions(merge: true));
  }

  /// Refaz todos os alarmes locais a partir dos dados (também offline,
  /// porque o Firestore lê da cópia guardada no celular).
  static Future<void> sincronizar() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final db = FirebaseFirestore.instance;

    await _local.cancelAll();
    final pets = await db.collection('pets').where('membros', arrayContains: uid).get();

    for (final doc in pets.docs) {
      final pet = Pet.fromDoc(doc);
      final vac = await doc.reference.collection('vacinas').get();
      final lem = await doc.reference.collection('lembretes').get();

      for (final v in vac.docs.map(Vacina.fromDoc)) {
        if (v.dataAplicada != null || v.dataPrevista == null) continue;
        await _agendarEvento(
          chave: 'vac-${pet.id}-${v.id}',
          pet: pet.nome,
          oque: 'vacina ${v.nome} (${v.dose})',
          data: v.dataPrevista!,
        );
      }

      for (final l in lem.docs.map(Lembrete.fromDoc)) {
        switch (l.tipo) {
          case TipoLembrete.remedio:
            if (l.horario != null) await _agendarDiario(pet.nome, l);
          case TipoLembrete.racao:
            final dias = l.diasDeRacao;
            if (dias != null) {
              final quando = DateTime.now().add(Duration(days: (dias - 4).clamp(0, 999)));
              await _agendar(
                id: _id('rac-${pet.id}-${l.id}'),
                titulo: 'Ração do ${pet.nome} acabando',
                corpo: 'Faltam uns 4 dias de ração. Que tal pedir agora?',
                quando: DateTime(quando.year, quando.month, quando.day, 10),
              );
            }
          default:
            if (l.proximaData != null) {
              await _agendarEvento(
                chave: 'lem-${pet.id}-${l.id}',
                pet: pet.nome,
                oque: l.tipo.rotulo.toLowerCase(),
                data: l.proximaData!,
              );
            }
        }
      }
    }
  }

  /// 7 dias antes, 1 dia antes, no dia, 2 dias depois. Sempre às 9h.
  static Future<void> _agendarEvento({
    required String chave,
    required String pet,
    required String oque,
    required DateTime data,
  }) async {
    final dia = DateTime(data.year, data.month, data.day, 9);
    final etapas = <(int, String, String)>[
      (-7, 'Daqui a 7 dias', 'O $pet tem $oque daqui a uma semana.'),
      (-1, 'Amanhã!', 'Amanhã o $pet tem $oque.'),
      (0, 'É hoje!', 'Hoje o $pet tem $oque.'),
      (2, 'Atrasado', 'O $pet está com $oque atrasado. Marque no app quando fizer.'),
    ];
    for (final (offset, titulo, corpo) in etapas) {
      await _agendar(
        id: _id('$chave$offset'),
        titulo: '$titulo · $pet',
        corpo: corpo,
        quando: dia.add(Duration(days: offset)),
      );
    }
  }

  static Future<void> _agendarDiario(String pet, Lembrete l) async {
    final p = l.horario!.split(':');
    final agora = tz.TZDateTime.now(tz.local);
    var quando = tz.TZDateTime(tz.local, agora.year, agora.month, agora.day,
        int.parse(p[0]), int.parse(p.length > 1 ? p[1] : '0'));
    if (quando.isBefore(agora)) quando = quando.add(const Duration(days: 1));
    await _local.zonedSchedule(
      _id('rem-${l.id}'),
      'Hora do remédio do $pet 💊',
      '${l.titulo}. Abra o app e aperte "Já dei".',
      quando,
      _detalhes,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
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
      id,
      titulo,
      corpo,
      t,
      _detalhes,
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
    );
  }

  static int _id(String s) => s.hashCode & 0x7fffffff;
}
