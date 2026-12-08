# Pet em Dia 🐾 — Seu pet em dia, sem papel, sem stress.

App em Flutter + Firebase. Este pacote tem **todo o código** do app, do backend e da página do QR.

## O que tem em cada pasta

| Pasta / arquivo | O que é |
|---|---|
| `lib/` | O app (telas, regras de vacina, avisos, PDF, OCR) |
| `lib/config.dart` | **Único arquivo que você precisa editar** (ID do projeto, WhatsApp, preços) |
| `lib/logica/calendario_vacinas.dart` | Regras das vacinas (WSAVA 2024) |
| `lib/logica/racas.dart` | Raças pequenas e de focinho curto |
| `lib/logica/doses.dart` | Vermífugo e antipulgas pelo peso |
| `functions/` | Backend: cascata da família, cupom, WhatsApp, QR |
| `public/achei.html` | Página que abre quando alguém escaneia a plaquinha |
| `firestore.rules` / `storage.rules` | Segurança do banco e das fotos |
| `android_ajustes/` | O que colar nos arquivos do Android |
| `exemplo_parceiro.json` | Modelo de petshop parceiro |

---

## Passo a passo para rodar (primeira vez)

**Instalar as ferramentas (só uma vez no computador)**

1. Instale o **Flutter**: https://docs.flutter.dev/get-started/install (escolha Windows → Android).
2. Instale o **Android Studio** (ele vem com o emulador de celular).
3. Instale o **Node.js 22 ou mais novo**: https://nodejs.org
4. Abra o terminal e rode:
   ```
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   ```

**Criar o projeto**

5. No terminal, dentro da pasta onde quer guardar:
   ```
   flutter create --org br.com.petemdia --project-name pet_em_dia pet_em_dia
   ```
6. Copie **por cima** da pasta criada tudo que veio neste pacote:
   `lib/`, `functions/`, `public/`, `pubspec.yaml`, `firebase.json`, `firestore.rules`, `firestore.indexes.json`, `storage.rules`.

**Criar o Firebase**

7. Entre em https://console.firebase.google.com → **Adicionar projeto** → nome `pet-em-dia`.
8. Mude o projeto para o plano **Blaze** (pago por uso; o uso pequeno sai grátis). É obrigatório para Cloud Functions.
9. No console, ative:
   - **Authentication → Método de login → Telefone**
   - **Firestore Database → Criar** (local: `southamerica-east1` São Paulo)
   - **Storage → Começar** (mesmo local)
10. No terminal, dentro da pasta do projeto:
    ```
    firebase login
    flutterfire configure
    ```
    Escolha o projeto `pet-em-dia` e marque Android e iOS. Isso cria o arquivo `lib/firebase_options.dart` sozinho.

**Ajustar o Android**

11. Abra `android_ajustes/AndroidManifest_COLAR.xml` e cole as partes em `android/app/src/main/AndroidManifest.xml` (onde está indicado).
12. Abra `android_ajustes/build_gradle_TROCAR.txt` e faça as 3 mudanças em `android/app/build.gradle`.
13. No console do Firebase → ⚙️ Configurações do projeto → seu app Android → **Adicionar impressão digital** (SHA-1). Para pegar o SHA-1:
    ```
    cd android
    ./gradlew signingReport
    ```
    (Sem isso o login por SMS não funciona.)
    Dica: apague o arquivo `test/widget_test.dart` que o Flutter cria — ele é de exemplo e não serve aqui.

**Configurar e publicar o backend**

14. Abra `lib/config.dart` e troque `SEU-PROJETO` pelo ID do seu projeto (ex: `pet-em-dia-1a2b3`) e o WhatsApp comercial.
15. Abra `public/achei.html` e troque o número `5541999999999` pelo mesmo WhatsApp.
16. No terminal:
    ```
    firebase use --add
    cd functions
    npm install
    cd ..
    firebase deploy --only firestore,storage,hosting,functions:entrarNaFamilia,functions:pegarCupom,functions:cascataRemedio,functions:petPublico,functions:avisarTutor
    ```
    (As funções de WhatsApp ficam para depois, quando a API da Meta estiver aprovada — ver abaixo.)

**Rodar o app**

17. Abra o emulador (ou ligue o celular no cabo com "Depuração USB" ligada) e rode:
    ```
    flutter pub get
    flutter run
    ```

**Liberar o Plus para testar**

18. No console → Firestore → `usuarios` → seu usuário → mude o campo `plano` de `gratis` para `plus`.

**Cadastrar um petshop parceiro**

19. Firestore → **Iniciar coleção** `parceiros` → crie um documento seguindo `exemplo_parceiro.json`.

---

## WhatsApp (Plus) — quando a API oficial da Meta estiver pronta

1. Na Meta, crie e aprove 3 modelos de mensagem (idioma Português BR):
   - `pet_lembrete_amanha`: "Oi {{1}}, amanhã o {{2}} tem {{3}}. 🐾"
   - `pet_remedio_atrasado`: "{{1}}, o remédio do {{2}} das {{3}} ainda não foi marcado. Pode conferir?"
   - `pet_achado`: "{{1}}, alguém achou o {{2}}! Fale com a pessoa: {{3}}"
2. Você mesmo cadastra as chaves no terminal (elas não aparecem no código):
   ```
   firebase functions:secrets:set WHATSAPP_TOKEN
   firebase functions:secrets:set WHATSAPP_PHONE_ID
   firebase functions:secrets:set WHATSAPP_VERIFY
   ```
3. Publique: `firebase deploy --only functions`
4. Na Meta, o endereço do webhook é o da função `whatsappWebhook` (aparece no terminal depois do deploy).

---

## Como funcionam os avisos

- **Alarme local (offline):** o próprio celular agenda 7 dias antes, 1 dia antes, no dia e 2 dias depois (às 9h). Remédio toca todo dia no horário. Funciona sem internet.
- **Cascata da família:** a cada 5 min o servidor confere. Se o remédio passou 30 min sem "Já dei", avisa o 2º da família; 30 min depois, o 3º (ex: Ana → Carlos → avó).
- **Achou o pet:** quem escaneia o QR manda WhatsApp para o número do Pet em Dia ou deixa recado na página. A família recebe. O número do tutor nunca aparece.

## Regras de vacina (resumo)

Baseado na diretriz WSAVA 2024 — a última dose do filhote tem que ser com **16 semanas ou mais**.

- **Cachorro:** V10 com 45, 66 e 87 dias + **dose final com 112 dias (16 semanas)**. Antirrábica com 87 dias. Reforço anual.
- **Gato:** V3/V4 com 60, 81 e 102 dias + **dose final com 116 dias**. Antirrábica com 102 dias. Reforço anual.
- Gripe canina, giárdia, leishmaniose e FeLV: **opcionais, o veterinário decide** (o app não inventa data).
- Pet adulto: o app pede a data da última vacina (ou a foto da carteirinha) e calcula o próximo reforço.
- Sempre aparece: *"Calendário informativo, decisão final do veterinário."*

## Falta fazer (próximas etapas)

1. **Cobrança do Plus pela Google Play / App Store** (`in_app_purchase` + validação no servidor). A Play Store não aceita cobrança de assinatura por Pix/WhatsApp.
2. **Painel web do Petshop Parceiro** (cadastrar ofertas e dar baixa no cupom).
3. Ícone do app e tela de abertura com a logo.
