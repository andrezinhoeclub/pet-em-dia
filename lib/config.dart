/// ============================================================
/// CONFIGURAÇÕES DO PET EM DIA — troque aqui, num lugar só.
/// ============================================================

/// Supabase → Project Settings → API.
/// Use a chave PÚBLICA ("anon" / "publishable"). Ela é feita para ficar
/// dentro do app. NUNCA coloque aqui a "service_role" / "secret".
const supabaseUrl = 'https://zhntqdaffqjxxsugbxpy.supabase.co';
const supabaseChavePublica = 'sb_publishable_iBeMdU3hsikJ5wrg1x1G-A_30yBpCe7';

/// Página que abre quando alguém escaneia o QR da plaquinha
/// (fica no GitHub Pages, pasta docs/ do repositório).
const urlBaseQr = 'https://andrezinhoeclub.github.io/pet-em-dia/achei';
String urlDoQr(String qrId) => '$urlBaseQr?p=$qrId';

/// WhatsApp comercial do Pet em Dia (só números, com 55 + DDD).
const whatsappPetEmDia = '5541995906901';

/// Preços (só para mostrar na tela; quem cobra é a loja do Google/Apple).
const precoPlusMensal = 'R\$ 14,90/mês';
const precoPlusAnual = 'R\$ 129/ano';
const precoPlaquinha = 'R\$ 49,90';

/// Versão mostrada em Configurações (igual ao pubspec.yaml).
const versaoApp = '1.0.2';

/// Páginas públicas (GitHub Pages).
const urlPrivacidade = 'https://andrezinhoeclub.github.io/pet-em-dia/privacidade';
const urlExcluirConta = 'https://andrezinhoeclub.github.io/pet-em-dia/excluir-conta';
