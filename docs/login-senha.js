// Pet em Dia · entrar com e-mail e senha (usado no admin e na Área do Parceiro).
// Precisa de: window.sb (cliente Supabase) e um <div id="login"> com o botão do Google.
(function () {
  const css = `
  .ls-ou{display:flex;align-items:center;gap:10px;width:100%;max-width:340px;margin:4px 0;opacity:.75;font-size:14px;color:#fff}
  .ls-ou:before,.ls-ou:after{content:"";flex:1;height:1px;background:rgba(255,255,255,.4)}
  .ls-form{width:100%;max-width:340px;display:flex;flex-direction:column;gap:10px}
  .ls-form input{width:100%;box-sizing:border-box;border:0;border-radius:12px;padding:13px;font-size:16px;font-family:inherit}
  #login .ls-form button,.ls-card button,#ls-tela .ls-card button{width:100%;background:#FF7A00;color:#fff;border:0;border-radius:12px;padding:13px;font-weight:800;font-size:16px;cursor:pointer;font-family:inherit}
  #login .ls-link{color:#FFD9B3;font-weight:700;font-size:15px;cursor:pointer;margin-top:4px;background:none;border:0;font-family:inherit;width:auto;max-width:none;padding:6px}
  .ls-msg{min-height:20px;font-size:14px;color:#FFD9B3;max-width:340px}
  #ls-tela{position:fixed;inset:0;background:#0B3D2E;z-index:3000;display:flex;flex-direction:column;align-items:center;justify-content:center;padding:20px;color:#fff;text-align:center;gap:12px}
  #ls-tela h2{margin:0;font-size:26px}
  .ls-card{background:#fff;color:#1b1b1b;border-radius:18px;padding:18px;width:100%;max-width:360px;box-sizing:border-box;text-align:left;display:flex;flex-direction:column;gap:10px}
  .ls-card input{width:100%;box-sizing:border-box;border:2px solid #ddd;border-radius:12px;padding:12px;font-size:16px;font-family:inherit}
  .ls-card .ls-cinza{color:#666;font-size:14px;margin:0}
  #ls-tela .ls-card .ls-volta{background:#fff;color:#0B3D2E;border:2px solid #0B3D2E}`;
  const st = document.createElement("style");
  st.textContent = css;
  document.head.appendChild(st);

  const pagina = location.origin + location.pathname;
  const login = document.getElementById("login");
  const bloco = document.createElement("div");
  bloco.style.cssText = "display:flex;flex-direction:column;align-items:center;gap:10px;width:100%";
  bloco.innerHTML = `
    <div class="ls-ou">ou</div>
    <form class="ls-form" id="ls-entrar">
      <input type="email" id="ls-email" placeholder="E-mail" autocomplete="username" required>
      <input type="password" id="ls-senha" placeholder="Senha" autocomplete="current-password" required>
      <button type="submit">Entrar</button>
    </form>
    <button class="ls-link" type="button" id="ls-esqueci">Primeiro acesso ou esqueci a senha</button>
    <div class="ls-msg" id="ls-msg"></div>`;
  login.appendChild(bloco);
  const msg = (t) => (document.getElementById("ls-msg").textContent = t || "");

  document.getElementById("ls-entrar").addEventListener("submit", async (e) => {
    e.preventDefault();
    msg("Entrando…");
    const { error } = await sb.auth.signInWithPassword({
      email: document.getElementById("ls-email").value.trim(),
      password: document.getElementById("ls-senha").value,
    });
    if (error) {
      msg(/invalid/i.test(error.message)
        ? "E-mail ou senha errados. Se nunca criou senha, toque em \"Primeiro acesso\"."
        : /confirm/i.test(error.message) ? "Confirme o e-mail primeiro (veja sua caixa de entrada)." : error.message);
      return;
    }
    msg("");
  });

  function tela(html) {
    let t = document.getElementById("ls-tela");
    if (!t) { t = document.createElement("div"); t.id = "ls-tela"; document.body.appendChild(t); }
    t.innerHTML = `<img src="img/logo.png" width="72" height="72" alt="">` + html;
    return t;
  }
  function fecharTela() { document.getElementById("ls-tela")?.remove(); }

  // 1) Pede o link por e-mail (cria o acesso se ainda não existir)
  document.getElementById("ls-esqueci").addEventListener("click", () => {
    tela(`<h2>Criar ou trocar senha</h2>
      <p style="margin:0;opacity:.85">Use o e-mail que o Pet em Dia cadastrou para você.</p>
      <div class="ls-card">
        <b style="color:#0B3D2E;font-size:18px">📧 Mandamos um link</b>
        <input type="email" id="ls-email2" placeholder="seu@email.com" value="${document.getElementById("ls-email").value}">
        <button id="ls-enviar">Enviar link para o e-mail</button>
        <p class="ls-cinza" id="ls-msg2">Abra o e-mail no celular ou no computador, toque no link e escolha a senha.</p>
        <button class="ls-volta" id="ls-voltar">Voltar</button>
      </div>`);
    document.getElementById("ls-voltar").onclick = fecharTela;
    document.getElementById("ls-enviar").onclick = async () => {
      const email = document.getElementById("ls-email2").value.trim();
      if (!email.includes("@")) return (document.getElementById("ls-msg2").textContent = "Digite um e-mail válido.");
      document.getElementById("ls-msg2").textContent = "Enviando…";
      const { data: liberado } = await sb.rpc("email_liberado", { p_email: email });
      if (!liberado) return (document.getElementById("ls-msg2").textContent =
        "Este e-mail ainda não foi liberado. Entre com o Google e toque em \"Quero ser parceiro\", ou fale com o Pet em Dia.");
      const { error } = await sb.auth.signInWithOtp({
        email, options: { shouldCreateUser: true, emailRedirectTo: pagina + "?senha=1" },
      });
      document.getElementById("ls-msg2").textContent = error
        ? (/seconds|rate/i.test(error.message) ? "Espere 1 minuto e tente de novo." : error.message)
        : "✅ Link enviado para " + email + ". Confira também o spam.";
    };
  });

  // 2) Voltou pelo link: escolhe a senha
  async function talvezPedirSenha() {
    if (!new URLSearchParams(location.search).has("senha")) return;
    const { data: { session } } = await sb.auth.getSession();
    if (!session) return;
    tela(`<h2>Escolha sua senha</h2>
      <p style="margin:0;opacity:.85">${session.user.email} · pelo menos 8 caracteres</p>
      <div class="ls-card">
        <input type="password" id="ls-n1" placeholder="Nova senha" autocomplete="new-password">
        <input type="password" id="ls-n2" placeholder="Repita a senha" autocomplete="new-password">
        <button id="ls-salvar">Salvar e entrar</button>
        <p class="ls-cinza" id="ls-msg3"></p>
      </div>`);
    document.getElementById("ls-salvar").onclick = async () => {
      const a = document.getElementById("ls-n1").value, b = document.getElementById("ls-n2").value;
      const m = document.getElementById("ls-msg3");
      if (a.length < 8) return (m.textContent = "A senha precisa ter pelo menos 8 caracteres.");
      if (a !== b) return (m.textContent = "As duas senhas não são iguais.");
      m.textContent = "Salvando…";
      const { error } = await sb.auth.updateUser({ password: a });
      if (error) return (m.textContent = error.message);
      history.replaceState(null, "", pagina);
      fecharTela();
    };
  }
  sb.auth.onAuthStateChange((ev) => { if (ev === "SIGNED_IN") talvezPedirSenha(); });
  talvezPedirSenha();
})();
