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
// "ACHEI SEU PET" — chamada pela página do QR (docs/achei.html).
// Quem achou manda nome, telefone e recado. A família recebe push.
// O telefone do tutor NUNCA é mostrado para quem achou.

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return new Response("", { status: 405, headers: cors });

  const json = (obj: unknown, status = 200) =>
    new Response(JSON.stringify(obj), { status, headers: { ...cors, "Content-Type": "application/json" } });

  const { p, nome, telefone, mensagem } = await req.json().catch(() => ({}));
  const db = admin();
  const { data: pet } = await db.from("pets").select("id, nome, sexo").eq("qr_id", String(p ?? "").toUpperCase()).maybeSingle();
  if (!pet) return json({ erro: "QR não encontrado" }, 404);

  // Freio contra spam: no máximo 10 recados por pet por hora.
  const umaHora = new Date(Date.now() - 3600_000).toISOString();
  const { count } = await db.from("achados").select("id", { count: "exact", head: true })
    .eq("pet_id", pet.id).gt("criado_em", umaHora);
  if ((count ?? 0) >= 10) return json({ erro: "Muitas mensagens. Tente mais tarde." }, 429);

  const recado = {
    pet_id: pet.id,
    nome: String(nome || "Alguém").slice(0, 40),
    telefone: String(telefone || "").replace(/[^\d+]/g, "").slice(0, 20),
    mensagem: String(mensagem || "Achei seu pet!").slice(0, 300),
  };
  await db.from("achados").insert(recado);

  const { data: familia } = await db.from("membros_pet").select("user_id").eq("pet_id", pet.id);
  for (const m of familia ?? []) {
    await pushPara(db, m.user_id, `🐾 Acharam ${pet.sexo === "femea" ? "a" : "o"} ${pet.nome}!`,
      `${recado.nome}: "${recado.mensagem}"${recado.telefone ? ` · Contato: ${recado.telefone}` : ""}`);
  }
  return json({ ok: true });
});
