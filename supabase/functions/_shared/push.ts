// Envio de notificação push pelo Firebase Cloud Messaging (FCM v1).
// O FCM é GRÁTIS e funciona no plano Spark do Firebase (sem cartão).
//
// Segredo necessário (você mesmo cadastra no painel do Supabase:
// Edge Functions → Secrets):  FCM_SERVICE_ACCOUNT  = conteúdo do arquivo
// JSON da "conta de serviço" do Firebase. Nunca coloque no código.
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

export function admin(): SupabaseClient {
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
export async function pushPara(db: SupabaseClient, userId: string, titulo: string, corpo: string) {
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

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
