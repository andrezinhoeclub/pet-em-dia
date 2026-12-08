// ================================================================
// Pet em Dia · EXCLUIR CONTA (arquivo único: cole tudo no Supabase)
// Chamada pelo app (Configurações → Excluir minha conta) e pela
// página web excluir-conta.html. Apaga fotos, pets, histórico e o login.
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
  const jwt = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const db = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);

  // Quem está pedindo? (só a própria pessoa pode se excluir)
  const { data: quem, error } = await db.auth.getUser(jwt);
  if (error || !quem?.user) return json({ erro: "Entre na conta de novo." }, 401);
  const uid = quem.user.id;

  // 1) Fotos dos pets que são dela (pets da família de outra pessoa ficam).
  const { data: pets } = await db.from("pets").select("id").eq("dono_id", uid);
  for (const p of pets ?? []) {
    const { data: arquivos } = await db.storage.from("pets").list(p.id, { limit: 1000 });
    const caminhos = (arquivos ?? []).map((a) => `${p.id}/${a.name}`);
    if (caminhos.length) await db.storage.from("pets").remove(caminhos);
  }

  // 2) Apaga o login. O resto (perfil, pets, vacinas, lembretes, família,
  //    cupons) sai junto, porque o banco apaga em cascata.
  const { error: e2 } = await db.auth.admin.deleteUser(uid);
  if (e2) return json({ erro: e2.message }, 500);
  return json({ ok: true });
});
