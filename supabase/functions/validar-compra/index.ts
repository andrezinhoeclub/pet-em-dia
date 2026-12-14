// ================================================================
// Pet em Dia · VALIDAR COMPRA DO PLUS (arquivo único: cole tudo no Supabase)
// O app manda o "recibo" da Google; aqui conferimos direto com a Google
// e, se estiver pago, liberamos o Plus até a data de vencimento.
// Deixe "Verify JWT" LIGADO nesta função.
// Usa o segredo PLAY_SERVICE_ACCOUNT (ou, se não existir, o FCM_SERVICE_ACCOUNT).
// ================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

const PACOTE = "br.com.petemdia.pet_em_dia";
const PRODUTOS = ["plus_mensal", "plus_anual"];

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

type ContaServico = { client_email: string; private_key: string };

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
    scope: "https://www.googleapis.com/auth/androidpublisher",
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
  const j = await r.json();
  if (!j.access_token) throw new Error("Google recusou a conta de serviço: " + JSON.stringify(j));
  return j.access_token;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  const json = (obj: unknown, status = 200) =>
    new Response(JSON.stringify(obj), { status, headers: { ...cors, "Content-Type": "application/json" } });

  try {
    const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
    const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
    const { data: quem } = await db.auth.getUser(jwt);
    if (!quem?.user) return json({ erro: "Entre na conta de novo." }, 401);
    const uid = quem.user.id;

    const { token, produto } = await req.json().catch(() => ({}));
    if (!token || !PRODUTOS.includes(produto)) return json({ erro: "Compra inválida." }, 400);

    // O mesmo recibo não pode liberar Plus para duas contas.
    const { data: ja } = await db.from("compras").select("user_id").eq("token", token).maybeSingle();
    if (ja && ja.user_id !== uid) return json({ erro: "Esta compra é de outra conta." }, 403);

    const bruto = Deno.env.get("PLAY_SERVICE_ACCOUNT") ?? Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (!bruto) return json({ erro: "Servidor sem a chave da Google Play." }, 500);
    const acesso = await tokenGoogle(JSON.parse(bruto));

    const base = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${PACOTE}/purchases`;
    const r = await fetch(`${base}/subscriptionsv2/tokens/${encodeURIComponent(token)}`, {
      headers: { Authorization: `Bearer ${acesso}` },
    });
    const a = await r.json();
    if (!r.ok) return json({ erro: "A Google não confirmou a compra.", detalhe: a?.error?.message }, 400);

    const dono = a.externalAccountIdentifiers?.obfuscatedExternalAccountId;
    if (dono && dono !== uid) return json({ erro: "Esta compra é de outra conta." }, 403);

    const itens = (a.lineItems ?? []).filter((i: { productId: string }) => PRODUTOS.includes(i.productId));
    const vence = itens
      .map((i: { expiryTime: string }) => new Date(i.expiryTime))
      .sort((x: Date, y: Date) => y.getTime() - x.getTime())[0];
    // Plano pré-pago ("pagar só 1 vez"): não renova sozinho.
    const avulso = itens.some((i: { prepaidPlan?: unknown }) => !!i.prepaidPlan);
    const valido = vence && vence.getTime() > Date.now() &&
      ["SUBSCRIPTION_STATE_ACTIVE", "SUBSCRIPTION_STATE_IN_GRACE_PERIOD", "SUBSCRIPTION_STATE_CANCELED"]
        .includes(a.subscriptionState);

    await db.from("compras").upsert({
      token, user_id: uid, produto, expira: vence?.toISOString() ?? null, estado: a.subscriptionState,
    });
    if (!valido) return json({ ok: false, plus: false, estado: a.subscriptionState });

    // Confirma o recebimento para a Google (senão ela devolve o dinheiro em 3 dias).
    if (a.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING") {
      await fetch(`${base}/subscriptions/${produto}/tokens/${encodeURIComponent(token)}:acknowledge`, {
        method: "POST",
        headers: { Authorization: `Bearer ${acesso}`, "Content-Type": "application/json" },
        body: "{}",
      });
    }

    await db.from("perfis").update({
      plano: "plus",
      plano_ate: vence.toISOString(),
      plano_origem: "google_play",
      plano_motivo: avulso
        ? (produto === "plus_anual" ? "Pagamento único · 1 ano (Google Play)" : "Pagamento único · 1 mês (Google Play)")
        : (produto === "plus_anual" ? "Assinatura anual (Google Play)" : "Assinatura mensal (Google Play)"),
    }).eq("id", uid);

    return json({ ok: true, plus: true, ate: vence.toISOString(), avulso });
  } catch (e) {
    return json({ erro: String(e) }, 500);
  }
});
