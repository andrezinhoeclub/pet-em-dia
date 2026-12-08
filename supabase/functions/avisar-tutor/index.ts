// "ACHEI SEU PET" — chamada pela página do QR (docs/achei.html).
// Quem achou manda nome, telefone e recado. A família recebe push.
// O telefone do tutor NUNCA é mostrado para quem achou.
import { admin, cors, pushPara } from "../_shared/push.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return new Response("", { status: 405, headers: cors });

  const json = (obj: unknown, status = 200) =>
    new Response(JSON.stringify(obj), { status, headers: { ...cors, "Content-Type": "application/json" } });

  const { p, nome, telefone, mensagem } = await req.json().catch(() => ({}));
  const db = admin();
  const { data: pet } = await db.from("pets").select("id, nome").eq("qr_id", String(p ?? "").toUpperCase()).maybeSingle();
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
    await pushPara(db, m.user_id, `🐾 Acharam o ${pet.nome}!`,
      `${recado.nome}: "${recado.mensagem}"${recado.telefone ? ` · Contato: ${recado.telefone}` : ""}`);
  }
  return json({ ok: true });
});
