// CASCATA DA FAMÍLIA — roda a cada 5 minutos (agendado no cron.sql).
// Se o remédio passou 30 min sem "Já dei", avisa o 2º da família;
// mais 30 min, o 3º (ex: Ana → Carlos → avó).
// Pode ser chamada por qualquer um sem problema: só envia o que já venceu
// e marca o que enviou (não repete).
import { admin, pushPara } from "../_shared/push.ts";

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

    const { data: pet } = await db.from("pets").select("nome").eq("id", l.pet_id).single();
    const { data: familia } = await db
      .from("membros_pet").select("user_id, nome, ordem").eq("pet_id", l.pet_id).order("ordem");
    const quem = familia?.[nivel];
    if (quem && pet) {
      const anterior = familia?.[nivel - 1]?.nome || "o tutor";
      await pushPara(db, quem.user_id, `💊 ${pet.nome} ainda sem remédio`,
        `${anterior} não marcou o remédio das ${l.horario}. Pode conferir e apertar "Já dei"?`);
      enviados++;
    }
    await db.from("lembretes").update({ cascata_dia: hoje, cascata_nivel: nivel }).eq("id", l.id);
  }
  return new Response(JSON.stringify({ ok: true, enviados }), {
    headers: { "Content-Type": "application/json" },
  });
});
