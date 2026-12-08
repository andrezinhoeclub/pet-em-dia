/// ============================================================
/// CONFIGURAÇÕES DO PET EM DIA — troque aqui, num lugar só.
/// (Nada de senha ou chave secreta neste arquivo!)
/// ============================================================

/// ID do projeto Firebase (aparece no console do Firebase).
const projetoFirebase = 'SEU-PROJETO';

/// Página que abre quando alguém escaneia o QR da plaquinha.
const urlBaseQr = 'https://$projetoFirebase.web.app/achei';
String urlDoQr(String qrId) => '$urlBaseQr?p=$qrId';

/// WhatsApp comercial do Pet em Dia (só números, com 55 + DDD).
const whatsappPetEmDia = '5541999999999';

/// Preços (só para mostrar na tela; quem cobra é a loja do Google/Apple).
const precoPlusMensal = 'R\$ 14,90/mês';
const precoPlusAnual = 'R\$ 129/ano';
const precoPlaquinha = 'R\$ 49,90';
