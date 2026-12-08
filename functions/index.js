/**
 * PET EM DIA — Cloud Functions (backend)
 *
 * 1. entrarNaFamilia  → familiar entra com o código de convite
 * 2. pegarCupom       → gera cupom PETEMDIA-1234
 * 3. cascataRemedio   → a cada 5 min: se ninguém apertou "Já dei" em 30 min,
 *                       avisa o próximo da família (esposa, depois avó...)
 * 4. whatsappDiario   → todo dia 9h: "Oi Ana, amanhã o Thor tem vermífugo" (Plus)
 * 5. petPublico       → dados públicos do QR (nome e foto, SEM telefone)
 * 6. avisarTutor      → quem achou o pet manda recado pela página do QR
 * 7. whatsappWebhook  → quem achou manda WhatsApp pro número do Pet em Dia,
 *                       e o robô repassa pro tutor (o número do tutor fica oculto)
 *
 * Chaves secretas (NUNCA no código). Você mesmo cadastra no terminal:
 *   firebase functions:secrets:set WHATSAPP_TOKEN
 *   firebase functions:secrets:set WHATSAPP_PHONE_ID
 *   firebase functions:secrets:set WHATSAPP_VERIFY
 */
const { onCall, onRequest, HttpsError } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { defineSecret } = require("firebase-functions/params");
const { setGlobalOptions } = require("firebase-functions/v2");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const FUSO = "America/Sao_Paulo";
setGlobalOptions({ region: "southamerica-east1", maxInstances: 10 });

const WHATSAPP_TOKEN = defineSecret("WHATSAPP_TOKEN");
const WHATSAPP_PHONE_ID = defineSecret("WHATSAPP_PHONE_ID");
const WHATSAPP_VERIFY = defineSecret("WHATSAPP_VERIFY");

// ---------------------------------------------------------------- utilidades
function agoraSP() {
  // Data/hora "de parede" em São Paulo.
  const s = new Date().toLocaleString("en-US", { timeZone: FUSO });
  return new Date(s);
}
function diaSP(d = agoraSP()) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}
function diaDeTimestamp(ts) {
  if (!ts) return null;
  const d = new Date(ts.toDate().toLocaleString("en-US", { timeZone: FUSO }));
  return diaSP(d);
}

async function tokensDe(uid) {
  const u = await db.collection("usuarios").doc(uid).get();
  return (u.exists && u.data().fcmTokens) || [];
}

async function pushPara(uid, titulo, corpo) {
  const tokens = await tokensDe(uid);
  if (!tokens.length) return;
  const r = await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title: titulo, body: corpo },
    android: { priority: "high", notification: { channelId: "avisos_pet", color: "#FF7A00" } },
    apns: { payload: { aps: { sound: "default" } } },
  });
  // Limpa tokens que não existem mais.
  const ruins = [];
  r.responses.forEach((x, i) => {
    if (!x.success && /not-registered|invalid-argument/.test(x.error?.code || "")) ruins.push(tokens[i]);
  });
  if (ruins.length) {
    await db.collection("usuarios").doc(uid).update({
      fcmTokens: admin.firestore.FieldValue.arrayRemove(...ruins),
    });
  }
}

/** Envia modelo (template) aprovado na Meta. Só para Plus. */
function segredo(param) {
  try { return param.value(); } catch (e) { return ""; } // WhatsApp ainda não configurado
}

async function whatsapp(telefoneE164, template, parametros) {
  const token = segredo(WHATSAPP_TOKEN);
  const phoneId = segredo(WHATSAPP_PHONE_ID);
  if (!token || !phoneId || !telefoneE164) return;
  await fetch(`https://graph.facebook.com/v20.0/${phoneId}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({
      messaging_product: "whatsapp",
      to: telefoneE164.replace(/\D/g, ""),
      type: "template",
      template: {
        name: template,
        language: { code: "pt_BR" },
        components: [{ type: "body", parameters: parametros.map((t) => ({ type: "text", text: String(t) })) }],
      },
    }),
  });
}

/** Mensagem de texto livre (só vale dentro da janela de 24h de conversa). */
async function whatsappTexto(telefone, texto) {
  const token = segredo(WHATSAPP_TOKEN);
  const phoneId = segredo(WHATSAPP_PHONE_ID);
  if (!token || !phoneId) return;
  await fetch(`https://graph.facebook.com/v20.0/${phoneId}/messages`, {
    method: "POST",
    headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ messaging_product: "whatsapp", to: telefone, type: "text", text: { body: texto } }),
  });
}

async function ehPlus(uid) {
  const u = await db.collection("usuarios").doc(uid).get();
  return u.exists && u.data().plano === "plus";
}

// ---------------------------------------------------------------- 1. família
exports.entrarNaFamilia = onCall(async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Entre no app primeiro.");
  const codigo = String(req.data?.codigo || "").toUpperCase().trim();
  const nome = String(req.data?.nome || "").slice(0, 40);
  const conv = await db.collection("convites").doc(codigo).get();
  if (!conv.exists) throw new HttpsError("not-found", "Código inválido.");
  const c = conv.data();
  const criado = c.criadoEm?.toDate?.() || new Date(0);
  if (Date.now() - criado.getTime() > 7 * 24 * 3600 * 1000) {
    throw new HttpsError("deadline-exceeded", "Código vencido.");
  }
  if (!(await ehPlus(c.criadoPor))) throw new HttpsError("permission-denied", "Recurso do Plus.");

  const ref = db.collection("pets").doc(c.petId);
  await db.runTransaction(async (t) => {
    const pet = await t.get(ref);
    if (!pet.exists) throw new HttpsError("not-found", "Pet não existe mais.");
    const p = pet.data();
    if ((p.membros || []).includes(uid)) return;
    const familia = p.familia || [];
    familia.push({ uid, nome, ordem: familia.length + 1 });
    t.update(ref, { membros: admin.firestore.FieldValue.arrayUnion(uid), familia });
  });
  return { ok: true, petId: c.petId };
});

// ---------------------------------------------------------------- 2. cupom
exports.pegarCupom = onCall(async (req) => {
  const uid = req.auth?.uid;
  if (!uid) throw new HttpsError("unauthenticated", "Entre no app primeiro.");
  const { parceiroId, ofertaId } = req.data || {};
  const parc = await db.collection("parceiros").doc(String(parceiroId)).get();
  if (!parc.exists || !parc.data().ativo) throw new HttpsError("not-found", "Parceiro não encontrado.");
  const oferta = (parc.data().ofertas || []).find((o) => String(o.id) === String(ofertaId));
  if (!oferta) throw new HttpsError("not-found", "Oferta não encontrada.");

  // Já pegou e não usou? Devolve o mesmo.
  const ja = await db.collection("cupons")
    .where("uid", "==", uid).where("parceiroId", "==", parc.id)
    .where("ofertaId", "==", String(ofertaId)).where("usado", "==", false).limit(1).get();
  if (!ja.empty) return { codigo: ja.docs[0].id };

  for (let i = 0; i < 10; i++) {
    const codigo = `PETEMDIA-${Math.floor(1000 + Math.random() * 9000)}`;
    const ref = db.collection("cupons").doc(codigo);
    try {
      await ref.create({
        uid, parceiroId: parc.id, ofertaId: String(ofertaId), titulo: oferta.titulo,
        descontoPct: oferta.descontoPct || null, usado: false,
        criadoEm: admin.firestore.FieldValue.serverTimestamp(),
      });
      return { codigo };
    } catch (e) { /* código repetido: tenta outro */ }
  }
  throw new HttpsError("resource-exhausted", "Tente de novo.");
});

// ---------------------------------------------------------------- 3. cascata
// Quando o WhatsApp estiver configurado, acrescente aqui: secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_ID]
exports.cascataRemedio = onSchedule({ schedule: "every 5 minutes", timeZone: FUSO }, async () => {
  const agora = agoraSP();
  const hoje = diaSP(agora);
  const lembs = await db.collectionGroup("lembretes").where("tipo", "==", "remedio").get();

  for (const doc of lembs.docs) {
    const l = doc.data();
    if (!l.horario) continue;
    if (diaDeTimestamp(l.ultimaConfirmacao) === hoje) continue; // já deram

    const [h, m] = l.horario.split(":").map(Number);
    const hora = new Date(agora); hora.setHours(h, m || 0, 0, 0);
    const atraso = (agora - hora) / 60000;
    if (atraso < 30) continue;

    const nivel = Math.floor(atraso / 30); // 30 min → 1, 60 min → 2 ...
    const env = l.cascata || {};
    if (env.dia === hoje && env.nivel >= nivel) continue;

    const petRef = doc.ref.parent.parent;
    const pet = (await petRef.get()).data();
    if (!pet) continue;
    const familia = [...(pet.familia || [])].sort((a, b) => a.ordem - b.ordem);
    const quem = familia[nivel]; // 0 = tutor (alarme local), 1 = próximo...
    if (quem) {
      const anterior = familia[nivel - 1]?.nome || "o tutor";
      await pushPara(quem.uid,
        `💊 ${pet.nome} ainda sem remédio`,
        `${anterior} não marcou o remédio das ${l.horario}. Pode conferir e apertar "Já dei"?`);
      if (await ehPlus(pet.donoUid)) {
        const u = await db.collection("usuarios").doc(quem.uid).get();
        await whatsapp(u.data()?.telefone, "pet_remedio_atrasado", [quem.nome, pet.nome, l.horario])
          .catch(() => {});
      }
    }
    await doc.ref.update({ cascata: { dia: hoje, nivel } });
  }
});

// ---------------------------------------------------------------- 4. WhatsApp diário (Plus)
exports.whatsappDiario = onSchedule(
  { schedule: "0 9 * * *", timeZone: FUSO, secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_ID] },
  async () => {
    const amanha = agoraSP(); amanha.setDate(amanha.getDate() + 1);
    const alvo = diaSP(amanha);
    const plus = await db.collection("usuarios").where("plano", "==", "plus").get();

    for (const u of plus.docs) {
      const user = u.data();
      if (!user.telefone || user.whatsappLembretes === false) continue;
      const pets = await db.collection("pets").where("donoUid", "==", u.id).get();
      for (const p of pets.docs) {
        const pet = p.data();
        const itens = [];
        (await p.ref.collection("lembretes").get()).forEach((d) => {
          const l = d.data();
          if (l.proximaData && diaDeTimestamp(l.proximaData) === alvo) itens.push(nomeTipo(l));
        });
        (await p.ref.collection("vacinas").where("dataAplicada", "==", null).get()).forEach((d) => {
          const v = d.data();
          if (v.dataPrevista && diaDeTimestamp(v.dataPrevista) === alvo) itens.push(`vacina ${v.nome}`);
        });
        for (const oque of itens) {
          // Modelo aprovado na Meta: "Oi {{1}}, amanhã o {{2}} tem {{3}}."
          await whatsapp(user.telefone, "pet_lembrete_amanha",
            [user.nome || "tutor", pet.nome, oque]).catch(() => {});
        }
      }
    }
  });

function nomeTipo(l) {
  return { vermifugo: "vermífugo", antipulgas: "antipulgas", banho: "banho" }[l.tipo] || l.titulo || "lembrete";
}

// ---------------------------------------------------------------- 5 e 6. página do QR
function cors(res) {
  res.set("Access-Control-Allow-Origin", "*");
  res.set("Access-Control-Allow-Headers", "Content-Type");
}

exports.petPublico = onRequest(async (req, res) => {
  cors(res);
  const qr = await db.collection("qr").doc(String(req.query.p || "")).get();
  if (!qr.exists) return res.status(404).json({ erro: "QR não encontrado" });
  const { nome, fotoUrl, especie } = qr.data(); // nada de telefone aqui
  res.json({ nome, fotoUrl: fotoUrl || null, especie });
});

exports.avisarTutor = onRequest(async (req, res) => {
  cors(res);
  if (req.method === "OPTIONS") return res.status(204).send("");
  if (req.method !== "POST") return res.status(405).send("");
  const { p, nome, telefone, mensagem } = req.body || {};
  const qr = await db.collection("qr").doc(String(p || "")).get();
  if (!qr.exists) return res.status(404).json({ erro: "QR não encontrado" });

  // Freio contra spam: no máximo 10 recados por pet por hora.
  const petRef = db.collection("pets").doc(qr.data().petId);
  const umaHora = admin.firestore.Timestamp.fromMillis(Date.now() - 3600 * 1000);
  const recentes = await petRef.collection("achados").where("criadoEm", ">", umaHora).get();
  if (recentes.size >= 10) return res.status(429).json({ erro: "Muitas mensagens. Tente mais tarde." });

  const recado = {
    nome: String(nome || "Alguém").slice(0, 40),
    telefone: String(telefone || "").replace(/[^\d+]/g, "").slice(0, 20),
    mensagem: String(mensagem || "").slice(0, 300),
    criadoEm: admin.firestore.FieldValue.serverTimestamp(),
  };
  await petRef.collection("achados").add(recado);

  const pet = (await petRef.get()).data();
  for (const m of pet.familia || []) {
    await pushPara(m.uid, `🐾 Acharam o ${pet.nome}!`,
      `${recado.nome}: "${recado.mensagem}"${recado.telefone ? ` · Contato: ${recado.telefone}` : ""}`);
  }
  res.json({ ok: true });
});

// ---------------------------------------------------------------- 7. WhatsApp: quem achou → tutor
exports.whatsappWebhook = onRequest(
  { secrets: [WHATSAPP_TOKEN, WHATSAPP_PHONE_ID, WHATSAPP_VERIFY] },
  async (req, res) => {
    // Verificação da Meta (configuração do webhook).
    if (req.method === "GET") {
      if (req.query["hub.verify_token"] === WHATSAPP_VERIFY.value()) {
        return res.status(200).send(req.query["hub.challenge"]);
      }
      return res.sendStatus(403);
    }
    res.sendStatus(200); // responde rápido para a Meta

    const msgs = req.body?.entry?.[0]?.changes?.[0]?.value?.messages || [];
    for (const msg of msgs) {
      const texto = msg.text?.body || "";
      const codigo = (texto.match(/c[oó]digo\s+([A-Z0-9]{10})/i) || [])[1];
      if (!codigo) continue;
      const qr = await db.collection("qr").doc(codigo.toUpperCase()).get();
      if (!qr.exists) continue;
      const petRef = db.collection("pets").doc(qr.data().petId);
      const pet = (await petRef.get()).data();
      await petRef.collection("achados").add({
        nome: "WhatsApp", telefone: `+${msg.from}`, mensagem: texto.slice(0, 300),
        criadoEm: admin.firestore.FieldValue.serverTimestamp(),
      });
      for (const m of pet.familia || []) {
        await pushPara(m.uid, `🐾 Acharam o ${pet.nome}!`,
          `Mensagem pelo WhatsApp de +${msg.from}: "${texto.slice(0, 120)}"`);
        const u = await db.collection("usuarios").doc(m.uid).get();
        // Modelo: "{{1}}, alguém achou o {{2}}! Fale com a pessoa: {{3}}"
        await whatsapp(u.data()?.telefone, "pet_achado", [m.nome, pet.nome, `+${msg.from}`]).catch(() => {});
      }
      await whatsappTexto(msg.from,
        `Obrigado! 💚 Já avisamos a família do ${pet.nome}. Eles vão falar com você por aqui.`).catch(() => {});
    }
  });
