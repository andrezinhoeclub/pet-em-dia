// Busca endereço no mapa (OpenStreetMap) tentando várias formas de escrever.
// Ex.: "R. Rodrigues Rabêlo, 0 - Vila Marise, Inhumas - GO" → acha "Rua Rodrigues Rabelo, Inhumas, Goiás".
// Devolve { lat, lon, address, exato } ou null. exato=false quando só achou o bairro/cidade.
const UFS = { AC:"Acre", AL:"Alagoas", AP:"Amapá", AM:"Amazonas", BA:"Bahia", CE:"Ceará", DF:"Distrito Federal",
  ES:"Espírito Santo", GO:"Goiás", MA:"Maranhão", MT:"Mato Grosso", MS:"Mato Grosso do Sul", MG:"Minas Gerais",
  PA:"Pará", PB:"Paraíba", PR:"Paraná", PE:"Pernambuco", PI:"Piauí", RJ:"Rio de Janeiro", RN:"Rio Grande do Norte",
  RS:"Rio Grande do Sul", RO:"Rondônia", RR:"Roraima", SC:"Santa Catarina", SP:"São Paulo", SE:"Sergipe", TO:"Tocantins" };
const ABREV = [[/^R\.?\s+/i, "Rua "], [/^Av\.?\s+/i, "Avenida "], [/^Al\.?\s+/i, "Alameda "], [/^Trav?\.?\s+/i, "Travessa "],
  [/^Rod\.?\s+/i, "Rodovia "], [/^Est\.?\s+/i, "Estrada "], [/^Pç\.?\s+|^Pca\.?\s+|^Praça\s+/i, "Praça "]];
const semAcento = (s) => s.normalize("NFD").replace(/[̀-ͯ]/g, "");

async function acharEndereco(texto, cidadeExtra){
  const partes = String(texto || "").split(/\s+-\s+|,/).map((p) => p.trim()).filter(Boolean);
  if (cidadeExtra && !partes.some((p) => semAcento(p).toLowerCase() === semAcento(cidadeExtra).toLowerCase())) partes.push(cidadeExtra.trim());
  let uf = "";
  if (partes.length && /^[A-Za-z]{2}$/.test(partes[partes.length - 1]) && UFS[partes[partes.length - 1].toUpperCase()]) {
    uf = UFS[partes.pop().toUpperCase()];
  }
  let rua = partes.shift() || "";
  ABREV.forEach(([re, troca]) => { rua = rua.replace(re, troca); });
  rua = rua.replace(/\s+\d+\s*$/, "");                          // "Rua X 100" → "Rua X"
  const resto = partes.filter((p) => !/^(n[º°o.]?\s*)?\d+[a-z]?$|^s\/?n$/i.test(p)); // tira número / s/n
  const cidade = resto.length ? resto[resto.length - 1] : "";
  const bairro = resto.length > 1 ? resto[resto.length - 2] : "";
  const fim = [cidade, uf].filter(Boolean).join(", ");
  const tentativas = [
    [texto, true],
    [[rua, bairro, fim].filter(Boolean).join(", "), true],
    [[rua, fim].filter(Boolean).join(", "), true],
    [semAcento([rua, fim].filter(Boolean).join(", ")), true],
    [[bairro, fim].filter(Boolean).join(", "), false],
    [fim, false],
  ].filter(([q], i, l) => q && l.findIndex(([x]) => x === q) === i);
  for (const [q, exato] of tentativas) {
    try {
      const r = await fetch("https://nominatim.openstreetmap.org/search?format=json&addressdetails=1&limit=1&countrycodes=br&q=" + encodeURIComponent(q));
      const j = await r.json();
      if (j.length) return { lat: Number(j[0].lat), lon: Number(j[0].lon), address: j[0].address || {}, exato };
    } catch (e) {}
    await new Promise((ok) => setTimeout(ok, 1000));             // o serviço pede 1 busca por segundo
  }
  return null;
}
