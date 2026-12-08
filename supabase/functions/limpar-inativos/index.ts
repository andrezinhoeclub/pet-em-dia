// ================================================================
// Pet em Dia · LIMPAR CONTAS PARADAS (arquivo único: cole tudo no Supabase)
// Chamada só pelo painel admin. Apaga as contas paradas há X meses
// (a mesma lista que o painel mostra), com fotos, pets e histórico.
// Deixe "Verify JWT" LIGADO nesta função.
// ================================================================
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  const json = (obj: unknown, status = 200) =>
    new Response(JSON.stringify(obj), { status, headers: { ...cors, "Content-Type": "application/json" } });

  const url = Deno.env.get("SUPABASE_URL")!;
  const auth = req.headers.get("Authorization") ?? "";
  const { meses } = await req.json().catch(() => ({ meses: 0 }));

  // Lista feita COMO o admin: se não for admin, o banco recusa.
  const comoAdmin = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { Authorization: auth } },
  });
  const { data: lista, error } = await comoAdmin.rpc("admin_inativos", { p_meses: Number(meses) });
  if (error) return json({ erro: error.message }, 403);

  const db = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  let apagados = 0;
  const falhas: string[] = [];

  for (const u of (lista ?? []).slice(0, 300)) {
    // Fotos dos pets dele
    const { data: pets } = await db.from("pets").select("id").eq("dono_id", u.id);
    for (const p of pets ?? []) {
      const { data: arquivos } = await db.storage.from("pets").list(p.id, { limit: 1000 });
      const caminhos = (arquivos ?? []).map((a) => `${p.id}/${a.name}`);
      if (caminhos.length) await db.storage.from("pets").remove(caminhos);
    }
    // Login (o resto sai em cascata)
    const { error: e } = await db.auth.admin.deleteUser(u.id);
    if (e) falhas.push(`${u.email}: ${e.message}`); else apagados++;
  }

  return json({ ok: true, apagados, falhas, restam: Math.max(0, (lista?.length ?? 0) - 300) });
});
