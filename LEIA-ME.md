# Pet em Dia 🐾 — Seu pet em dia, sem papel, sem stress.

App em **Flutter + Supabase**. Login com **Google**. Sem cartão de crédito.
O Firebase entra **só** para entregar notificações push (plano grátis Spark, sem cartão).

## Onde fica cada coisa

| Pasta / arquivo | O que é |
|---|---|
| `lib/` | O app (telas, regras de vacina, avisos, PDF, OCR) |
| `lib/config.dart` | **Endereço e chave pública do Supabase**, WhatsApp, preços |
| `lib/logica/calendario_vacinas.dart` | Regras das vacinas (WSAVA 2024) |
| `supabase/schema.sql` | Cria o banco inteiro (tabelas, segurança, funções) |
| `supabase/cron.sql` | Agenda a cascata da família (a cada 5 min) |
| `supabase/functions/` | Funções do servidor: `cascata` e `avisar-tutor` |
| `docs/achei.html` | Página que abre quando alguém escaneia a plaquinha (GitHub Pages) |
| `.devcontainer/` | Monta o computador na nuvem (Codespaces) com Flutter pronto |

Tudo roda pelo **GitHub Codespaces** (no navegador). Não precisa instalar nada no Mac.

---

## Passo a passo (uma vez só)

### A. Supabase (banco, login e fotos)
1. Em https://supabase.com crie um projeto **pet-em-dia** (região São Paulo). Plano Free, sem cartão.
2. **SQL Editor → New query** → cole o conteúdo de `supabase/schema.sql` → **Run**.
3. **Project Settings → API**: copie a **Project URL** e a chave **anon / publishable** (é pública, pode ficar no app).
   Cole as duas em `lib/config.dart` e em `docs/achei.html`.
   ⚠️ A chave **service_role / secret** NUNCA vai no código.

### B. Login com Google
4. Em https://console.cloud.google.com → **APIs e serviços → Credenciais → Criar credenciais → ID do cliente OAuth → Aplicativo da Web**.
   Em *URIs de redirecionamento autorizados* cole: `https://SEU-PROJETO.supabase.co/auth/v1/callback`
5. No Supabase: **Authentication → Sign In / Providers → Google** → ligue e cole o *Client ID* e o *Client Secret* (você mesmo cola; não mande para ninguém).
6. No Supabase: **Authentication → URL Configuration → Redirect URLs** → adicione `br.com.petemdia://login-callback`

### C. Funções do servidor (no terminal do Codespace)
7. `npx supabase login` (abre o navegador para você entrar)
8. `npx supabase functions deploy --project-ref SEU-PROJETO`
9. Volte ao **SQL Editor**, cole `supabase/cron.sql` (trocando SEU-PROJETO) → **Run**.

### D. Push entre celulares da família (opcional, grátis)
10. Em https://console.firebase.google.com crie um projeto (fica no plano **Spark**, sem cartão — **não** mude para Blaze).
11. No terminal do Codespace: `npx firebase-tools login --no-localhost` e depois `flutterfire configure` (escolha só Android).
12. Firebase → ⚙️ **Configurações → Contas de serviço → Gerar nova chave privada**. Abra o arquivo baixado, copie o conteúdo
    e cole em Supabase → **Edge Functions → Secrets** com o nome `FCM_SERVICE_ACCOUNT`. Você mesmo cola.

### E. Página do QR
13. No GitHub: **Settings → Pages → Branch: main / pasta /docs → Save**.
    A página fica em `https://andrezinhoeclub.github.io/pet-em-dia/achei`.

### F. Gerar o app para testar no celular Android
14. No terminal do Codespace: `flutter build apk --debug`
15. Na lista de arquivos à esquerda: `build/app/outputs/flutter-apk/app-debug.apk` → botão direito → **Download**.
16. Mande o arquivo para o celular Android (WhatsApp para você mesmo ou cabo) e instale.

### G. Liberar o Plus para testar
17. Supabase → **Table Editor → perfis** → no seu usuário mude `plano` para `plus`.

### H. Cadastrar petshop parceiro
18. Supabase → **Table Editor → parceiros → Insert row**, seguindo `exemplo_parceiro.json`.

---

## Como funcionam os avisos
- **Alarme no celular (offline):** 7 dias antes, 1 dia antes, no dia e 2 dias depois (9h). Remédio toca todo dia no horário.
- **Cascata da família:** a cada 5 min o servidor confere. Remédio 30 min sem "Já dei" → avisa o 2º da família; mais 30 min → o 3º.
- **Sem internet:** o app mostra o que já tinha e guarda o que for cadastrado numa fila, que é enviada quando a internet volta.

## Regras de vacina
Base WSAVA 2024 — última dose do filhote com **16 semanas ou mais**.
- **Cachorro:** V10 com 45, 66 e 87 dias + dose final com 112 dias. Antirrábica com 87 dias. Reforço anual.
- **Gato:** V3/V4 com 60, 81 e 102 dias + dose final com 116 dias. Antirrábica com 102 dias. Reforço anual.
- Gripe canina, giárdia, leishmaniose e FeLV: o veterinário decide.
- Sempre aparece: *"Calendário informativo, decisão final do veterinário."*

## Falta fazer
1. Cobrança do Plus pela Google Play (a loja não aceita Pix/WhatsApp para assinatura).
2. Painel web do Petshop Parceiro.
3. Lembretes por WhatsApp (quando a API oficial da Meta estiver aprovada).
4. Ícone do app e tela de abertura com a logo.
