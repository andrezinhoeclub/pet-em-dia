// ================================================================
// Arquivo único: cole TUDO no editor de Edge Functions do Supabase.
// ================================================================
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

function admin(): SupabaseClient {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );
}

type ContaServico = { client_email: string; private_key: string; project_id: string };

let tokenCache: { token: string; expira: number } | null = null;

function b64url(dados: ArrayBuffer | string): string {
  const bytes = typeof dados === "string" ? new TextEncoder().encode(dados) : new Uint8Array(dados);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function tokenGoogle(conta: ContaServico): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);
  if (tokenCache && tokenCache.expira > agora + 60) return tokenCache.token;

  const cabecalho = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const corpo = b64url(JSON.stringify({
    iss: conta.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: agora,
    exp: agora + 3600,
  }));
  const pem = conta.private_key.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const chave = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const assinatura = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5", chave, new TextEncoder().encode(`${cabecalho}.${corpo}`),
  );
  const jwt = `${cabecalho}.${corpo}.${b64url(assinatura)}`;

  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  const j = await r.json();
  tokenCache = { token: j.access_token, expira: agora + (j.expires_in ?? 3600) };
  return j.access_token;
}

/** Manda push para todos os celulares de um usuário. */
async function pushPara(db: SupabaseClient, userId: string, titulo: string, corpo: string) {
  const bruto = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!bruto) {
    console.warn("FCM_SERVICE_ACCOUNT não configurado: push não enviado.");
    return;
  }
  const conta = JSON.parse(bruto) as ContaServico;
  const { data: perfil } = await db.from("perfis").select("fcm_tokens").eq("id", userId).single();
  const tokens: string[] = perfil?.fcm_tokens ?? [];
  if (!tokens.length) return;

  const acesso = await tokenGoogle(conta);
  const invalidos: string[] = [];
  for (const token of tokens) {
    const r = await fetch(
      `https://fcm.googleapis.com/v1/projects/${conta.project_id}/messages:send`,
      {
        method: "POST",
        headers: { Authorization: `Bearer ${acesso}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: titulo, body: corpo },
            android: { priority: "HIGH", notification: { channel_id: "avisos_pet", color: "#FF7A00" } },
          },
        }),
      },
    );
    if (r.status === 404 || r.status === 400) invalidos.push(token);
  }
  if (invalidos.length) {
    await db.from("perfis")
      .update({ fcm_tokens: tokens.filter((t) => !invalidos.includes(t)) })
      .eq("id", userId);
  }
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

// ---------------------------------------------------------------
// CASCATA DA FAMÍLIA — roda a cada 5 minutos (agendado no cron.sql).
// Se o remédio passou 30 min sem "Já dei", avisa o 2º da família;
// mais 30 min, o 3º (ex: Ana → Carlos → avó).
// Pode ser chamada por qualquer um sem problema: só envia o que já venceu
// e marca o que enviou (não repete).

function agoraSP() {
  return new Date(new Date().toLocaleString("en-US", { timeZone: "America/Sao_Paulo" }));
}
function dia(d: Date) {
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
}

Deno.serve(async () => {
  const db = admin();
  const agora = agoraSP();
  const hoje = dia(agora);

  const { data: lembretes } = await db
    .from("lembretes")
    .select("id, pet_id, titulo, horario, ultima_confirmacao, cascata_dia, cascata_nivel")
    .eq("tipo", "remedio")
    .not("horario", "is", null);

  let enviados = 0;
  for (const l of lembretes ?? []) {
    if (l.ultima_confirmacao) {
      const u = new Date(new Date(l.ultima_confirmacao).toLocaleString("en-US", { timeZone: "America/Sao_Paulo" }));
      if (dia(u) === hoje) continue; // já deram hoje
    }
    const [h, m] = String(l.horario).split(":").map(Number);
    const hora = new Date(agora);
    hora.setHours(h, m || 0, 0, 0);
    const atraso = (agora.getTime() - hora.getTime()) / 60000;
    if (atraso < 30) continue;

    const nivel = Math.floor(atraso / 30); // 30 min → 1, 60 min → 2...
    if (l.cascata_dia === hoje && l.cascata_nivel >= nivel) continue;

    const { data: pet } = await db.from("pets").select("nome, dono_id").eq("id", l.pet_id).single();
    // Família pausada: se o Plus do dono venceu, não avisa os outros.
    const { data: donoPlus } = pet ? await db.rpc("eh_plus", { p_user: pet.dono_id }) : { data: false };
    if (!donoPlus) {
      await db.from("lembretes").update({ cascata_dia: hoje, cascata_nivel: nivel }).eq("id", l.id);
      continue;
    }
    const { data: familia } = await db
      .from("membros_pet").select("user_id, nome, ordem").eq("pet_id", l.pet_id).order("ordem");
    const quem = familia?.[nivel];
    if (quem && pet) {
      const anterior = familia?.[nivel - 1]?.nome || "o tutor";
      await pushPara(db, quem.user_id, `💊 ${pet.nome} ainda sem remédio`,
        `${anterior} não marcou o remédio das ${l.horario}. Pode conferir e apertar "Já cuidei"?`);
      enviados++;
    }
    await db.from("lembretes").update({ cascata_dia: hoje, cascata_nivel: nivel }).eq("id", l.id);
  }
  return new Response(JSON.stringify({ ok: true, enviados }), {
    headers: { "Content-Type": "application/json" },
  });
});
