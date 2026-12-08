// ================================================================
// Pet em Dia · AVISAR PROMOÇÃO (arquivo único: cole tudo no Supabase)
// Roda a cada 10 minutos (agendado na migração 09). Manda o aviso
// "Promoção nova perto de você" para quem está até 10 km da loja,
// no máximo 1 por semana por pessoa.
// Deixe "Verify JWT" DESLIGADO nesta função (igual à cascata).
// Usa o mesmo segredo FCM_SERVICE_ACCOUNT que a cascata já usa.
// ================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

type ContaServico = { client_email: string; private_key: string; project_id: string };

function b64url(dados: ArrayBuffer | string): string {
  const bytes = typeof dados === "string" ? new TextEncoder().encode(dados) : new Uint8Array(dados);
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function tokenGoogle(conta: ContaServico): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);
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
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${cabecalho}.${corpo}.${b64url(assinatura)}`,
  });
  return (await r.json()).access_token;
}

Deno.serve(async () => {
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const bruto = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!bruto) return new Response("FCM_SERVICE_ACCOUNT não configurado", { status: 500 });

  const { data: envios, error } = await db.rpc("promo_para_enviar");
  if (error) return new Response(error.message, { status: 500 });
  if (!envios?.length) return new Response("nada para enviar");

  const conta = JSON.parse(bruto) as ContaServico;
  const acesso = await tokenGoogle(conta);
  let enviados = 0;

  for (const e of envios) {
    const invalidos: string[] = [];
    for (const token of e.tokens ?? []) {
      const r = await fetch(`https://fcm.googleapis.com/v1/projects/${conta.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${acesso}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title: e.titulo, body: e.corpo },
            data: { tipo: "promo", parceiro_id: String(e.parceiro_id) },
            android: { notification: { channel_id: "avisos_pet", color: "#FF7A00" } },
          },
        }),
      });
      if (r.status === 404 || r.status === 400) invalidos.push(token); else enviados++;
    }
    if (invalidos.length) {
      await db.from("perfis")
        .update({ fcm_tokens: (e.tokens as string[]).filter((t) => !invalidos.includes(t)) })
        .eq("id", e.user_id);
    }
  }
  return new Response(`enviados: ${enviados}`);
});
