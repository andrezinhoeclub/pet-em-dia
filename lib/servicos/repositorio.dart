import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../logica/calendario_vacinas.dart';
import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import 'estado_app.dart';

/// Tudo que lê e grava no Firebase.
/// O Firestore guarda uma cópia no celular: funciona sem internet e
/// sincroniza sozinho quando a conexão volta.
class Repositorio {
  final _db = FirebaseFirestore.instance;
  final _fn = FirebaseFunctions.instanceFor(region: 'southamerica-east1');

  String get uid => FirebaseAuth.instance.currentUser!.uid;

  // ---------------- Usuário ----------------
  Stream<Map<String, dynamic>> usuario() => _db
      .collection('usuarios')
      .doc(uid)
      .snapshots()
      .map((s) => s.data() ?? {});

  // ---------------- Pets ----------------
  Stream<List<Pet>> meusPets() => _db
      .collection('pets')
      .where('membros', arrayContains: uid)
      .snapshots()
      .map((q) => q.docs.map(Pet.fromDoc).toList()
        ..sort((a, b) => a.nome.compareTo(b.nome)));

  Stream<Pet?> pet(String id) =>
      _db.collection('pets').doc(id).snapshots().map((s) => s.exists ? Pet.fromDoc(s) : null);

  Future<int> quantosPets() async {
    final q = await _db.collection('pets').where('donoUid', isEqualTo: uid).get();
    return q.size;
  }

  /// Salva o pet novo e já cria o calendário de vacinas.
  Future<String> criarPet({
    required String nome,
    required Especie especie,
    required String raca,
    required DateTime nascimento,
    required double pesoKg,
    required String sexo,
    required bool castrado,
    required String nomeTutor,
    File? foto,
  }) async {
    if (!estado.plus && await quantosPets() >= Limites.petsGratis) {
      throw LimitePlano('No plano grátis dá para cadastrar 1 pet. '
          'Assine o Plus para pets ilimitados.');
    }

    final ref = _db.collection('pets').doc();
    final qrId = _codigoAleatorio(10);
    String? fotoUrl;
    if (foto != null) fotoUrl = await _subirFoto(ref.id, foto);

    final pet = Pet(
      id: ref.id,
      donoUid: uid,
      membros: [uid],
      familia: [MembroFamilia(uid: uid, nome: nomeTutor, ordem: 1)],
      nome: nome.trim(),
      especie: especie,
      raca: raca,
      nascimento: nascimento,
      pesoKg: pesoKg,
      sexo: sexo,
      castrado: castrado,
      fotoUrl: fotoUrl,
      qrId: qrId,
    );

    final lote = _db.batch();
    lote.set(ref, pet.toMap());
    // Dados públicos mínimos para a página do QR (sem telefone!).
    lote.set(_db.collection('qr').doc(qrId), {
      'petId': ref.id,
      'nome': pet.nome,
      'fotoUrl': fotoUrl,
      'especie': especie.name,
    });
    for (final d in gerarCalendario(especie: especie, nascimento: nascimento)) {
      lote.set(ref.collection('vacinas').doc(), d.paraVacina().toMap());
    }
    await lote.commit();
    return ref.id;
  }

  Future<void> atualizarPeso(String petId, double kg) =>
      _db.collection('pets').doc(petId).update({'pesoKg': kg});

  Future<String> _subirFoto(String petId, File foto) async {
    final ref = FirebaseStorage.instance.ref('pets/$petId/foto.jpg');
    await ref.putFile(foto, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  // ---------------- Vacinas ----------------
  Stream<List<Vacina>> vacinas(String petId) => _db
      .collection('pets')
      .doc(petId)
      .collection('vacinas')
      .snapshots()
      .map((q) => q.docs.map(Vacina.fromDoc).toList()
        ..sort((a, b) {
          final da = a.dataAplicada ?? a.dataPrevista ?? DateTime(2100);
          final db = b.dataAplicada ?? b.dataPrevista ?? DateTime(2100);
          return da.compareTo(db);
        }));

  /// Marca como aplicada. Se for reforço anual, já agenda o próximo.
  Future<void> marcarAplicada(String petId, Vacina v, DateTime data) async {
    final col = _db.collection('pets').doc(petId).collection('vacinas');
    final lote = _db.batch();
    lote.update(col.doc(v.id), {'dataAplicada': Timestamp.fromDate(data)});
    if (v.dose.toLowerCase().contains('reforço')) {
      lote.set(
          col.doc(),
          Vacina(
            id: '',
            nome: v.nome,
            dose: 'Reforço anual',
            dataPrevista: proximoReforco(data),
          ).toMap());
    }
    await lote.commit();
  }

  /// Vacinas vindas da foto da carteirinha (OCR), já conferidas pelo tutor.
  Future<void> importarVacinas(String petId, List<Vacina> lista) async {
    final col = _db.collection('pets').doc(petId).collection('vacinas');
    final lote = _db.batch();
    for (final v in lista) {
      lote.set(col.doc(), v.toMap());
    }
    await lote.commit();
  }

  // ---------------- Lembretes ----------------
  Stream<List<Lembrete>> lembretes(String petId) => _db
      .collection('pets')
      .doc(petId)
      .collection('lembretes')
      .snapshots()
      .map((q) => q.docs.map(Lembrete.fromDoc).toList());

  Future<void> salvarLembrete(String petId, Lembrete l) async {
    final col = _db.collection('pets').doc(petId).collection('lembretes');
    if (l.id.isEmpty && !estado.plus) {
      final total = (await col.get()).size;
      if (total >= Limites.lembretesGratis) {
        throw LimitePlano('No plano grátis dá para ter 1 lembrete. '
            'Assine o Plus para lembretes ilimitados e estoque de ração.');
      }
    }
    if (l.id.isEmpty) {
      await col.add(l.toMap());
    } else {
      await col.doc(l.id).set(l.toMap());
    }
  }

  Future<void> apagarLembrete(String petId, String id) =>
      _db.collection('pets').doc(petId).collection('lembretes').doc(id).delete();

  /// Botão "Já dei". Para tarefas com intervalo, empurra a próxima data.
  Future<void> jaDei(String petId, Lembrete l, String nomeQuemDeu) async {
    final agora = DateTime.now();
    final dados = <String, dynamic>{
      'ultimaConfirmacao': Timestamp.fromDate(agora),
      'ultimaConfirmacaoPor': nomeQuemDeu,
    };
    if (l.intervaloDias != null && l.intervaloDias! > 0) {
      dados['proximaData'] =
          Timestamp.fromDate(agora.add(Duration(days: l.intervaloDias!)));
    }
    await _db
        .collection('pets')
        .doc(petId)
        .collection('lembretes')
        .doc(l.id)
        .update(dados);
  }

  /// Ração: abriu um pacote novo.
  Future<void> novoPacote(String petId, Lembrete l) => _db
      .collection('pets')
      .doc(petId)
      .collection('lembretes')
      .doc(l.id)
      .update({'inicioPacote': Timestamp.fromDate(DateTime.now())});

  // ---------------- Família ----------------
  /// Gera um código de 6 letras para a família entrar (Plus).
  Future<String> criarConvite(String petId) async {
    final codigo = _codigoAleatorio(6);
    await _db.collection('convites').doc(codigo).set({
      'petId': petId,
      'criadoPor': uid,
      'criadoEm': FieldValue.serverTimestamp(),
    });
    return codigo;
  }

  /// Quem recebeu o código entra na família (via Cloud Function).
  Future<void> entrarNaFamilia(String codigo, String nome) async {
    await _fn.httpsCallable('entrarNaFamilia').call({
      'codigo': codigo.trim().toUpperCase(),
      'nome': nome,
    });
  }

  Future<void> salvarOrdemFamilia(String petId, List<MembroFamilia> fam) =>
      _db.collection('pets').doc(petId).update({
        'familia': [
          for (var i = 0; i < fam.length; i++)
            MembroFamilia(uid: fam[i].uid, nome: fam[i].nome, ordem: i + 1).toMap()
        ],
      });

  // ---------------- Parceiros e cupons ----------------
  Stream<List<Map<String, dynamic>>> parceiros() => _db
      .collection('parceiros')
      .where('ativo', isEqualTo: true)
      .snapshots()
      .map((q) => q.docs.map((d) => {'id': d.id, ...d.data()}).toList());

  /// Gera cupom PETEMDIA-XXXX na Cloud Function (evita fraude).
  Future<String> pegarCupom(String parceiroId, String ofertaId) async {
    final r = await _fn.httpsCallable('pegarCupom').call({
      'parceiroId': parceiroId,
      'ofertaId': ofertaId,
    });
    return (r.data as Map)['codigo'] as String;
  }

  // ---------------- Utilidades ----------------
  String _codigoAleatorio(int tamanho) {
    const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sem 0/O/1/I
    final r = Random.secure();
    return List.generate(tamanho, (_) => letras[r.nextInt(letras.length)]).join();
  }
}

class LimitePlano implements Exception {
  final String mensagem;
  LimitePlano(this.mensagem);
  @override
  String toString() => mensagem;
}

final repo = Repositorio();
