import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../logica/calendario_vacinas.dart';
import '../models/datas.dart';
import '../models/lembrete.dart';
import '../models/pet.dart';
import '../models/vacina.dart';
import 'notificacoes.dart';

/// Tudo que lê e grava no Supabase.
///
/// SEM INTERNET:
/// - Tudo que já foi visto fica guardado no celular (cache) e aparece na hora.
/// - O que for cadastrado sem internet entra numa FILA e é enviado sozinho
///   quando a conexão volta. A tela já mostra a mudança na hora.
class Repositorio {
  SupabaseClient get _sb => Supabase.instance.client;
  late SharedPreferences _prefs;
  final _uuid = const Uuid();
  final Map<String, _Canal> _canais = {};
  Timer? _timerFila;

  String get uid => _sb.auth.currentUser!.id;

  Future<void> iniciar() async {
    _prefs = await SharedPreferences.getInstance();
    _timerFila ??= Timer.periodic(const Duration(seconds: 30), (_) => enviarFila());
    unawaited(enviarFila());
  }

  /// Ao sair da conta: apaga o cache deste celular.
  Future<void> limpar() async {
    for (final c in _canais.values) {
      await c.sub?.cancel();
    }
    _canais.clear();
    for (final k in _prefs.getKeys().where((k) => k.startsWith('c:') || k == 'fila')) {
      await _prefs.remove(k);
    }
  }

  // =====================================================================
  // LEITURA (tempo real + cache)
  // =====================================================================
  Stream<List<Map<String, dynamic>>> _observar(String tabela,
      {String? campo, String? valor, List<String> chave = const ['id']}) {
    final id = '$tabela|${campo ?? ''}|${valor ?? ''}';
    final canal = _canais.putIfAbsent(id, () => _Canal(tabela, campo, valor, chave));
    if (!canal.iniciado) {
      canal.iniciado = true;
      final salvo = _prefs.getString('c:$id');
      if (salvo != null) {
        canal.linhas = (jsonDecode(salvo) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      _conectar(id, canal);
    }
    return Stream.multi((saida) {
      saida.add(canal.linhas);
      final s = canal.ctrl.stream.listen(saida.add);
      saida.onCancel = s.cancel;
    });
  }

  /// Busca de novo no servidor (ex.: ao abrir a tela de Parceiros),
  /// caso o aviso em tempo real tenha se perdido.
  void recarregar(String tabela) {
    for (final e in _canais.entries.where((e) => e.value.tabela == tabela && e.value.iniciado)) {
      _conectar(e.key, e.value);
    }
  }

  void _conectar(String id, _Canal canal) {
    canal.sub?.cancel();
    final base = _sb.from(canal.tabela).stream(primaryKey: canal.chave);
    final fonte = canal.campo == null ? base : base.eq(canal.campo!, canal.valor!);
    canal.sub = fonte.listen(
      (linhas) => _publicar(id, canal, linhas),
      onError: (_) {
        // Sem internet: continua com o cache e tenta de novo em 15 s.
        Future.delayed(const Duration(seconds: 15), () => _conectar(id, canal));
      },
    );
  }

  void _publicar(String id, _Canal canal, List<Map<String, dynamic>> linhas) {
    canal.linhas = linhas;
    _prefs.setString('c:$id', jsonEncode(linhas));
    canal.ctrl.add(linhas);
  }

  /// Mostra uma mudança na tela antes de chegar no servidor.
  void _aplicarLocal(String tabela, String acao, Map<String, dynamic> dados,
      Map<String, dynamic> onde) {
    for (final e in _canais.entries.where((e) => e.value.tabela == tabela)) {
      final c = e.value;
      bool combina(Map<String, dynamic> l) => onde.entries.every((o) => '${l[o.key]}' == '${o.value}');
      var linhas = [...c.linhas];
      switch (acao) {
        case 'insert':
          if (c.campo != null && '${dados[c.campo]}' != c.valor) continue;
          linhas.removeWhere((l) => l['id'] == dados['id']);
          linhas.add(dados);
        case 'update':
          linhas = [for (final l in linhas) combina(l) ? {...l, ...dados} : l];
        case 'delete':
          linhas.removeWhere(combina);
      }
      _publicar(e.key, c, linhas);
    }
  }

  // =====================================================================
  // GRAVAÇÃO (com fila para quando estiver sem internet)
  // =====================================================================
  Future<void> _gravar(String tabela, String acao, dynamic dados,
      {Map<String, dynamic> onde = const {}, bool soOnline = false}) async {
    final lista = dados is List ? dados.cast<Map<String, dynamic>>() : [dados as Map<String, dynamic>];
    try {
      await _executar(tabela, acao, dados, onde);
      for (final d in lista) {
        _aplicarLocal(tabela, acao, d, onde.isEmpty ? {'id': d['id']} : onde);
      }
    } on PostgrestException catch (e) {
      if (e.message.contains('LIMITE_PLANO')) {
        throw LimitePlano(e.message.replaceAll('LIMITE_PLANO: ', '') +
            ' Assine o Plus para liberar.');
      }
      rethrow;
    } catch (e) {
      if (soOnline || e is AuthException || e is StorageException) rethrow;
      // Sem internet: guarda na fila e já mostra na tela.
      final fila = _lerFila()..add({'tabela': tabela, 'acao': acao, 'dados': dados, 'onde': onde});
      await _prefs.setString('fila', jsonEncode(fila));
      for (final d in lista) {
        _aplicarLocal(tabela, acao, d, onde.isEmpty ? {'id': d['id']} : onde);
      }
    }
  }

  Future<void> _executar(String tabela, String acao, dynamic dados, Map<String, dynamic> onde) async {
    switch (acao) {
      case 'insert':
        await _sb.from(tabela).insert(dados);
      case 'update':
        var q = _sb.from(tabela).update(dados as Map<String, dynamic>);
        for (final o in onde.entries) {
          q = q.eq(o.key, o.value);
        }
        await q;
      case 'delete':
        var q = _sb.from(tabela).delete();
        for (final o in onde.entries) {
          q = q.eq(o.key, o.value);
        }
        await q;
    }
  }

  List<Map<String, dynamic>> _lerFila() {
    final s = _prefs.getString('fila');
    if (s == null) return [];
    return (jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  bool _enviando = false;

  /// Envia o que ficou guardado sem internet (roda sozinho a cada 30 s).
  Future<void> enviarFila() async {
    if (_enviando || _sb.auth.currentUser == null) return;
    _enviando = true;
    try {
      final fila = _lerFila();
      while (fila.isNotEmpty) {
        final op = fila.first;
        try {
          await _executar(op['tabela'], op['acao'], op['dados'],
              Map<String, dynamic>.from(op['onde'] ?? {}));
        } on PostgrestException {
          // Recusado pelo servidor (ex: limite do plano): descarta.
        } catch (_) {
          break; // ainda sem internet
        }
        fila.removeAt(0);
        await _prefs.setString('fila', jsonEncode(fila));
      }
    } finally {
      _enviando = false;
    }
  }

  bool get temPendencias => _lerFila().isNotEmpty;

  // =====================================================================
  // USUÁRIO
  // =====================================================================
  Stream<Map<String, dynamic>> usuario() =>
      _observar('perfis', campo: 'id', valor: uid).map((l) => l.isEmpty ? {} : l.first);

  Future<void> salvarTokenPush(String token) async {
    final p = await _sb.from('perfis').select('fcm_tokens').eq('id', uid).maybeSingle();
    final atuais = List<String>.from(p?['fcm_tokens'] ?? const []);
    if (atuais.contains(token)) return;
    await _sb.from('perfis').update({'fcm_tokens': [...atuais, token]}).eq('id', uid);
  }

  // =====================================================================
  // PETS
  // =====================================================================
  Stream<List<Pet>> meusPets() => _combinar(
        _observar('pets'),
        _observar('membros_pet', chave: const ['pet_id', 'user_id']),
        (pets, membros) => pets
            .map((p) => Pet.fromMap(p, [
                  for (final m in membros)
                    if (m['pet_id'] == p['id']) MembroFamilia.fromMap(m)
                ]))
            .toList()
          ..sort((a, b) => a.nome.compareTo(b.nome)),
      );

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
    final id = _uuid.v4();
    String? fotoUrl;
    if (foto != null) {
      try {
        fotoUrl = await _subirFoto(id, foto);
      } catch (_) {
        // Sem internet: salva sem foto (dá para pôr depois).
      }
    }
    final pet = Pet(
      id: id,
      donoUid: uid,
      familia: const [],
      nome: nome.trim(),
      especie: especie,
      raca: raca,
      nascimento: nascimento,
      pesoKg: pesoKg,
      sexo: sexo,
      castrado: castrado,
      fotoUrl: fotoUrl,
      qrId: _codigoAleatorio(10),
    );
    await _gravar('pets', 'insert', pet.toMap());
    // O servidor coloca o dono na família sozinho; aqui só mostramos na hora.
    _aplicarLocal('membros_pet', 'insert',
        {'id': '$id-$uid', 'pet_id': id, 'user_id': uid, 'nome': nomeTutor, 'ordem': 1}, {});

    final vacinas = [
      for (final d in gerarCalendario(especie: especie, nascimento: nascimento))
        d.paraVacina().comId(_uuid.v4()).toMap(id)
    ];
    await _gravar('vacinas', 'insert', vacinas);
    return id;
  }

  /// Plus: edita os dados do pet.
  Future<void> atualizarPet(String petId, Map<String, dynamic> dados) =>
      _gravar('pets', 'update', {...dados, 'atualizado_em': DateTime.now().toUtc().toIso8601String()},
          onde: {'id': petId}, soOnline: true);

  /// Grátis e Plus: troca a foto (precisa de internet).
  Future<void> trocarFoto(String petId, File foto) async {
    final caminho = '$petId/foto-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _sb.storage.from('pets').upload(caminho, foto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    final url = _sb.storage.from('pets').getPublicUrl(caminho);
    await _gravar('pets', 'update', {'foto_url': url}, onde: {'id': petId}, soOnline: true);
  }

  /// Plus: guarda o pet (faleceu / doado). O histórico fica, os avisos param.
  Future<void> guardarPet(String petId, String status) => _gravar(
      'pets', 'update', {'status': status, 'status_em': DateTime.now().toUtc().toIso8601String()},
      onde: {'id': petId}, soOnline: true);

  /// Plus: volta o pet para a lista ativa.
  Future<void> reativarPet(String petId) =>
      _gravar('pets', 'update', {'status': 'ativo', 'status_em': null}, onde: {'id': petId}, soOnline: true);

  /// Plus: apaga o pet e TODO o histórico (vacinas, lembretes, recados).
  Future<void> excluirPet(String petId) async {
    final r = await _sb.from('pets').delete().eq('id', petId).select('id');
    if ((r as List).isEmpty) {
      throw LimitePlano('Só o dono do pet, com o plano Plus, pode excluir.');
    }
    for (final t in ['pets', 'vacinas', 'lembretes']) {
      _aplicarLocal(t, 'delete', {}, t == 'pets' ? {'id': petId} : {'pet_id': petId});
    }
  }

  /// Guarda a foto da carteirinha de papel (aparece na tela e vai no PDF).
  Future<void> adicionarFotoCarteirinha(String petId, File foto) async {
    final caminho = '$petId/carteirinha-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _sb.storage.from('pets').upload(caminho, foto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    final url = _sb.storage.from('pets').getPublicUrl(caminho);
    final p = await _sb.from('pets').select('carteirinha_fotos').eq('id', petId).single();
    final lista = [...List<String>.from(p['carteirinha_fotos'] ?? const []), url];
    await _gravar('pets', 'update', {'carteirinha_fotos': lista}, onde: {'id': petId}, soOnline: true);
  }

  /// Link da carteirinha online (ex: sistema da clínica veterinária).
  Future<void> adicionarLinkCarteirinha(String petId, String url) async {
    final p = await _sb.from('pets').select('carteirinha_links').eq('id', petId).single();
    final lista = [...List<String>.from(p['carteirinha_links'] ?? const []), url];
    await _gravar('pets', 'update', {'carteirinha_links': lista}, onde: {'id': petId}, soOnline: true);
  }

  Future<void> removerLinkCarteirinha(String petId, String url) async {
    final p = await _sb.from('pets').select('carteirinha_links').eq('id', petId).single();
    final lista = List<String>.from(p['carteirinha_links'] ?? const [])..remove(url);
    await _gravar('pets', 'update', {'carteirinha_links': lista}, onde: {'id': petId}, soOnline: true);
  }

  Future<void> removerFotoCarteirinha(String petId, String url) async {
    final p = await _sb.from('pets').select('carteirinha_fotos').eq('id', petId).single();
    final lista = List<String>.from(p['carteirinha_fotos'] ?? const [])..remove(url);
    await _gravar('pets', 'update', {'carteirinha_fotos': lista}, onde: {'id': petId}, soOnline: true);
  }

  Future<void> atualizarPeso(String petId, double kg) =>
      _gravar('pets', 'update', {'peso_kg': kg}, onde: {'id': petId});

  Future<String> _subirFoto(String petId, File foto) async {
    final caminho = '$petId/foto-${DateTime.now().millisecondsSinceEpoch}.jpg';
    await _sb.storage.from('pets').upload(caminho, foto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return _sb.storage.from('pets').getPublicUrl(caminho);
  }

  // =====================================================================
  // VACINAS
  // =====================================================================
  Stream<List<Vacina>> vacinas(String petId) =>
      _observar('vacinas', campo: 'pet_id', valor: petId).map((l) => l.map(Vacina.fromMap).toList()
        ..sort((a, b) {
          final da = a.dataAplicada ?? a.dataPrevista ?? DateTime(2100);
          final db = b.dataAplicada ?? b.dataPrevista ?? DateTime(2100);
          return da.compareTo(db);
        }));

  /// Marca como aplicada. Se for reforço anual, já agenda o próximo.
  Future<void> marcarAplicada(String petId, Vacina v, DateTime data) async {
    await _gravar('vacinas', 'update', {'data_aplicada': gravarData(data)}, onde: {'id': v.id});
    if (v.dose.toLowerCase().contains('reforço')) {
      final proxima = Vacina(
        id: _uuid.v4(),
        nome: v.nome,
        dose: 'Reforço anual',
        dataPrevista: proximoReforco(data),
      );
      await _gravar('vacinas', 'insert', proxima.toMap(petId));
    }
  }

  /// Vacinas vindas da foto da carteirinha (OCR), já conferidas pelo tutor.
  Future<void> importarVacinas(String petId, List<Vacina> lista) async {
    if (lista.isEmpty) return;
    await _gravar('vacinas', 'insert', [for (final v in lista) v.comId(_uuid.v4()).toMap(petId)]);
  }

  // =====================================================================
  // LEMBRETES
  // =====================================================================
  Stream<List<Lembrete>> lembretes(String petId) =>
      _observar('lembretes', campo: 'pet_id', valor: petId)
          .map((l) => l.map(Lembrete.fromMap).toList());

  Future<void> salvarLembrete(String petId, Lembrete l) async {
    final novo = l.id.isEmpty;
    if (novo) {
      // Novo lembrete: precisa de internet para conferir o limite do plano.
      await _gravar('lembretes', 'insert', l.toMap(petId)..['id'] = _uuid.v4(), soOnline: true);
    } else {
      await _gravar('lembretes', 'update', l.toMap(petId)..remove('id'), onde: {'id': l.id});
    }
  }

  Future<void> apagarLembrete(String petId, String id) =>
      _gravar('lembretes', 'delete', {'id': id}, onde: {'id': id});

  /// Botão "Já dei". Para tarefas com intervalo, empurra a próxima data.
  Future<void> jaDei(String petId, Lembrete l, String nomeQuemDeu) async {
    final agora = DateTime.now();
    await _gravar('lembretes', 'update', {
      'ultima_confirmacao': gravarDataHora(agora),
      'ultima_confirmacao_por': nomeQuemDeu,
      if (l.intervaloDias != null && l.intervaloDias! > 0)
        'proxima_data': gravarData(agora.add(Duration(days: l.intervaloDias!))),
    }, onde: {'id': l.id});
  }

  /// Ração: abriu um pacote novo.
  Future<void> novoPacote(String petId, Lembrete l) =>
      _gravar('lembretes', 'update', {'inicio_pacote': gravarData(DateTime.now())},
          onde: {'id': l.id});

  /// Para os alarmes do celular: todos os pets com vacinas e lembretes.
  Future<List<(Pet, List<Vacina>, List<Lembrete>)>> dadosParaAlarmes() async {
    final pets = await _buscar('pets');
    final membros = await _buscar('membros_pet', chave: const ['pet_id', 'user_id']);
    final saida = <(Pet, List<Vacina>, List<Lembrete>)>[];
    for (final p in pets) {
      final pet = Pet.fromMap(p, [
        for (final m in membros)
          if (m['pet_id'] == p['id']) MembroFamilia.fromMap(m)
      ]);
      final vac = await _buscar('vacinas', campo: 'pet_id', valor: pet.id);
      final lem = await _buscar('lembretes', campo: 'pet_id', valor: pet.id);
      saida.add((pet, vac.map(Vacina.fromMap).toList(), lem.map(Lembrete.fromMap).toList()));
    }
    return saida;
  }

  /// Lê direto do servidor; sem internet, usa o que está guardado no celular.
  Future<List<Map<String, dynamic>>> _buscar(String tabela,
      {String? campo, String? valor, List<String> chave = const ['id']}) async {
    final id = '$tabela|${campo ?? ''}|${valor ?? ''}';
    try {
      final base = _sb.from(tabela).select();
      final r = campo == null ? await base : await base.eq(campo, valor!);
      final canal = _canais.putIfAbsent(id, () => _Canal(tabela, campo, valor, chave));
      _publicar(id, canal, r);
      return r;
    } catch (_) {
      final salvo = _prefs.getString('c:$id');
      if (salvo == null) return [];
      return (jsonDecode(salvo) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }
  }

  // =====================================================================
  // FAMÍLIA
  // =====================================================================
  /// Gera um código de 6 letras para a família entrar (Plus).
  Future<String> criarConvite(String petId) async {
    final codigo = _codigoAleatorio(6);
    await _sb.from('convites').insert({'codigo': codigo, 'pet_id': petId});
    return codigo;
  }

  Future<void> entrarNaFamilia(String codigo, String nome) async {
    await _sb.rpc('entrar_na_familia', params: {'p_codigo': codigo, 'p_nome': nome});
  }

  /// Busca de novo os pets e a família (ex: depois de entrar com código).
  Future<void> recarregarPets() async {
    await _buscar('pets');
    await _buscar('membros_pet', chave: const ['pet_id', 'user_id']);
  }

  Future<void> salvarOrdemFamilia(String petId, List<MembroFamilia> fam) async {
    for (var i = 0; i < fam.length; i++) {
      await _gravar('membros_pet', 'update', {'ordem': i + 1},
          onde: {'pet_id': petId, 'user_id': fam[i].uid});
    }
  }

  /// Tira alguém da família do pet (dono remove; convidado sai sozinho).
  Future<void> removerFamiliar(String petId, String userId) => _gravar(
      'membros_pet', 'delete', <String, dynamic>{}, onde: {'pet_id': petId, 'user_id': userId}, soOnline: true);

  // =====================================================================
  // SAÚDE (consultas, exames, receitas, documentos) e MEUS VETERINÁRIOS
  // =====================================================================
  Stream<List<Map<String, dynamic>>> registrosSaude(String petId) =>
      _observar('registros_saude', campo: 'pet_id', valor: petId).map((l) =>
          [...l]..sort((a, b) => '${b['data']}${b['criado_em']}'.compareTo('${a['data']}${a['criado_em']}')));

  Future<void> salvarRegistroSaude(Map<String, dynamic> r) async {
    if (r['id'] == null) {
      await _gravar('registros_saude', 'insert', {...r, 'id': _uuid.v4()}, soOnline: true);
    } else {
      final id = r['id'];
      await _gravar('registros_saude', 'update', {...r}..remove('id'), onde: {'id': id}, soOnline: true);
    }
  }

  Future<void> apagarRegistroSaude(String id) =>
      _gravar('registros_saude', 'delete', <String, dynamic>{}, onde: {'id': id}, soOnline: true);

  /// Foto do exame, receita ou documento (fica na pasta do pet).
  Future<String> subirArquivoSaude(String petId, File foto) async {
    final caminho = '$petId/saude-${_uuid.v4()}.jpg';
    await _sb.storage.from('pets').upload(caminho, foto,
        fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return _sb.storage.from('pets').getPublicUrl(caminho);
  }

  Stream<List<Map<String, dynamic>>> veterinarios() => _observar('veterinarios').map((l) {
        int fav(Map m) => m['favorito'] == true ? 0 : 1;
        return [...l]..sort((x, y) => fav(x) != fav(y)
            ? fav(x) - fav(y)
            : '${x['nome']}'.toLowerCase().compareTo('${y['nome']}'.toLowerCase()));
      });

  Future<void> salvarVeterinario(Map<String, dynamic> v) async {
    if (v['id'] == null) {
      await _gravar('veterinarios', 'insert', {...v, 'id': _uuid.v4()}, soOnline: true);
    } else {
      final id = v['id'];
      await _gravar('veterinarios', 'update', {...v}..remove('id'), onde: {'id': id}, soOnline: true);
    }
  }

  Future<void> apagarVeterinario(String id) =>
      _gravar('veterinarios', 'delete', <String, dynamic>{}, onde: {'id': id}, soOnline: true);

  /// Telefone do tutor guardado no celular (vai no PDF quando ele quiser).
  String get telefoneTutor => _prefs.getString('telefone_tutor') ?? '';
  Future<void> guardarTelefoneTutor(String t) => _prefs.setString('telefone_tutor', t);

  /// Abre a página do app na Play Store para avaliar.
  Future<void> abrirAvaliacao() async {
    final abriu = await launchUrl(Uri.parse('market://details?id=br.com.petemdia.pet_em_dia'),
        mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!abriu) {
      await launchUrl(Uri.parse('https://play.google.com/store/apps/details?id=br.com.petemdia.pet_em_dia'),
          mode: LaunchMode.externalApplication);
    }
  }

  // =====================================================================
  // PARCEIROS E CUPONS
  // =====================================================================
  Stream<List<Map<String, dynamic>>> parceiros() =>
      _observar('parceiros').map((l) => l.where((p) => p['ativo'] == true).toList());

  /// Guarda o bairro aproximado (2 casas decimais ≈ 1 km) para o aviso de
  /// promoção perto de você. No máximo 1 vez por dia.
  Future<void> salvarLocal(double lat, double lng) async {
    final hoje = DateTime.now().toIso8601String().substring(0, 10);
    final chave = '$hoje ${lat.toStringAsFixed(2)} ${lng.toStringAsFixed(2)}';
    if (_prefs.getString('local_salvo') == chave) return;
    try {
      await _sb.rpc('salvar_local', params: {'p_lat': lat, 'p_lng': lng});
      await _prefs.setString('local_salvo', chave);
    } catch (_) {}
  }

  /// Liga/desliga o aviso "Promoção nova perto de você".
  Future<void> mudarAvisosPromo(bool ligado) => _gravar(
      'perfis', 'update', <String, dynamic>{'avisos_promo': ligado}, onde: {'id': uid}, soOnline: true);

  /// Pedido de avaliação na Play Store: só uma vez.
  bool get jaPediuAvaliacao => _prefs.getBool('pediu_avaliacao') ?? false;
  Future<void> marcarPediuAvaliacao() => _prefs.setBool('pediu_avaliacao', true);

  /// Cartão "Indique seu vet, petshop ou hotel": some depois de indicar; "Agora não" esconde 30 dias.
  bool get mostrarCartaoIndicar {
    if (_prefs.getBool('ja_indicou') ?? false) return false;
    final ate = _prefs.getInt('indicar_adiado_ate') ?? 0;
    return DateTime.now().millisecondsSinceEpoch > ate;
  }
  Future<void> marcarIndicou() => _prefs.setBool('ja_indicou', true);
  Future<void> adiarCartaoIndicar() => _prefs.setInt('indicar_adiado_ate',
      DateTime.now().add(const Duration(days: 30)).millisecondsSinceEpoch);

  /// Guia do primeiro uso fechado pela pessoa.
  bool get guiaFechado => _prefs.getBool('guia_fechado') ?? false;
  Future<void> fecharGuia() => _prefs.setBool('guia_fechado', true);

  /// Histórico de avisos (sininho). "Pet achado" vem para todos; o resto só no Plus.
  Future<Map<String, dynamic>> meusAvisos() async =>
      Map<String, dynamic>.from(await _sb.rpc('meus_avisos') as Map);

  Future<int> avisosNaoLidos() async {
    try {
      return (await _sb.rpc('avisos_nao_lidos') as num).toInt();
    } catch (_) {
      return 0;
    }
  }

  Future<void> marcarAvisosLidos() async {
    try {
      await _sb.rpc('marcar_avisos_lidos');
    } catch (_) {}
  }

  /// Meus cupons (para saber o que já peguei e o que já usei).
  Stream<List<Map<String, dynamic>>> meusCupons() =>
      _observar('cupons', campo: 'user_id', valor: uid, chave: const ['codigo']);

  /// Conta visita/clique para o parceiro ver em "Resultados". Nunca trava o app.
  void registrarEvento(String parceiroId, String tipo) {
    _sb.from('parceiro_eventos').insert({'parceiro_id': parceiroId, 'tipo': tipo}).catchError((_) => null);
  }

  /// Gera cupom PETEMDIA-XXXX no servidor (evita fraude).
  Future<String> pegarCupom(String parceiroId, String ofertaId) async {
    final r = await _sb.rpc('pegar_cupom', params: {'p_parceiro': parceiroId, 'p_oferta': ofertaId});
    return r as String;
  }

  // =====================================================================
  // PLANO (Plus pago vale também para o 1º familiar)
  // =====================================================================
  /// Situação do plano vinda do servidor; sem internet, a última guardada.
  /// Teste grátis de 7 dias: quando acaba (guardado no celular).
  DateTime? get fimDoTeste {
    final s = _prefs.getString('c:plano');
    if (s == null) return null;
    final p = jsonDecode(s) as Map;
    if (p['origem'] != 'teste' || p['ate'] is! String) return null;
    return DateTime.tryParse(p['ate'] as String);
  }

  /// Famílias em que fui convidado e que estão pausadas (o Plus do dono venceu).
  Future<List<(String pet, String dono)>> familiasPausadas() async {
    try {
      final r = await _sb.rpc('familias_pausadas') as List;
      return [for (final x in r) ((x['pet'] ?? '') as String, (x['dono'] ?? '') as String)];
    } catch (_) {
      return const [];
    }
  }

  /// Plus de pagamento único: data em que vence (para avisar 3 dias antes).
  DateTime? get vencimentoAvulso {
    final s = _prefs.getString('plus_avulso_ate');
    return s == null ? null : DateTime.tryParse(s);
  }
  Future<void> guardarVencimentoAvulso(DateTime? d) async {
    if (d == null) {
      await _prefs.remove('plus_avulso_ate');
    } else {
      await _prefs.setString('plus_avulso_ate', d.toIso8601String());
    }
    await Notificacoes.sincronizar();
  }

  Future<Map<String, dynamic>?> meuPlano() async {
    try {
      final r = Map<String, dynamic>.from(await _sb.rpc('meu_plano') as Map);
      final antes = _prefs.getString('c:plano');
      await _prefs.setString('c:plano', jsonEncode(r));
      final mudou = antes == null ||
          (jsonDecode(antes) as Map)['ate'] != r['ate'] || (jsonDecode(antes) as Map)['origem'] != r['origem'];
      if (mudou) unawaited(Notificacoes.sincronizar()); // reprograma o aviso do fim do teste
      return r;
    } catch (_) {
      final salvo = _prefs.getString('c:plano');
      return salvo == null ? null : Map<String, dynamic>.from(jsonDecode(salvo));
    }
  }


  /// Apaga a conta inteira no servidor (fotos, pets, histórico e login).
  Future<void> excluirConta() async {
    final r = await _sb.functions.invoke('excluir-conta');
    final dados = r.data is Map ? r.data as Map : const {};
    if (dados['ok'] != true) throw Exception(dados['erro'] ?? 'O servidor não confirmou.');
  }

  // =====================================================================
  // INDICAÇÕES de veterinário/petshop
  // =====================================================================
  Future<void> indicarLugar({
    required String tipo,
    required String nome,
    String? cidade,
    String? telefone,
    String? contato,
    String? motivo,
  }) async {
    String? limpo(String? v) => (v == null || v.trim().isEmpty) ? null : v.trim();
    await _sb.from('indicacoes').insert({
      'user_id': uid,
      'tipo': tipo,
      'nome': nome.trim(),
      'cidade': limpo(cidade),
      'telefone': limpo(telefone),
      'contato': limpo(contato),
      'motivo': limpo(motivo),
    });
  }

  // =====================================================================
  String _codigoAleatorio(int tamanho) {
    const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // sem 0/O/1/I
    final r = Random.secure();
    return List.generate(tamanho, (_) => letras[r.nextInt(letras.length)]).join();
  }
}

class _Canal {
  final String tabela;
  final String? campo;
  final String? valor;
  final List<String> chave;
  final ctrl = StreamController<List<Map<String, dynamic>>>.broadcast();
  List<Map<String, dynamic>> linhas = [];
  bool iniciado = false;
  StreamSubscription? sub;
  _Canal(this.tabela, this.campo, this.valor, this.chave);
}

/// Junta duas fontes de dados que mudam (ex: pets + família).
Stream<R> _combinar<A, B, R>(Stream<A> a, Stream<B> b, R Function(A, B) juntar) {
  return Stream.multi((saida) {
    A? ua;
    B? ub;
    var temA = false, temB = false;
    void emitir() {
      if (temA && temB) saida.add(juntar(ua as A, ub as B));
    }

    final sa = a.listen((v) {
      ua = v;
      temA = true;
      emitir();
    });
    final sb = b.listen((v) {
      ub = v;
      temB = true;
      emitir();
    });
    saida.onCancel = () {
      sa.cancel();
      sb.cancel();
    };
  });
}

class LimitePlano implements Exception {
  final String mensagem;
  LimitePlano(this.mensagem);
  @override
  String toString() => mensagem;
}

final repo = Repositorio();
