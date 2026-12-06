/* Bulle: the chat bubble. Paste on any site:
   <script src="https://bulle-assistant.netlify.app/widget.js" data-site="ID" defer></script>
   Optional: data-color="#1f6f5c" data-open="true" data-name="Nom affiché" */
(function () {
  var me = document.currentScript;
  if (!me) return;
  var site = me.getAttribute("data-site");
  if (!site) return;
  var api = new URL("/api/chat", me.src).href;
  var color = me.getAttribute("data-color") || "#1f6f5c";
  var title = me.getAttribute("data-name") || "Une question ?";
  var startOpen = me.getAttribute("data-open") === "true";
  var history = [];

  var host = document.createElement("div");
  host.style.cssText = "position:fixed;right:20px;bottom:20px;z-index:2147483000";
  var root = host.attachShadow({ mode: "open" });
  root.innerHTML =
    '<style>' +
    '*{box-sizing:border-box;font-family:system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}' +
    '.btn{width:60px;height:60px;border-radius:50%;border:0;background:' + color + ';color:#fff;cursor:pointer;box-shadow:0 6px 20px rgba(0,0,0,.25);display:flex;align-items:center;justify-content:center}' +
    '.btn svg{width:28px;height:28px}' +
    '.panel{position:absolute;right:0;bottom:76px;width:min(360px,calc(100vw - 40px));height:min(520px,calc(100vh - 120px));background:#fff;border-radius:16px;box-shadow:0 12px 40px rgba(0,0,0,.25);display:none;flex-direction:column;overflow:hidden}' +
    '.panel.open{display:flex}' +
    '.head{background:' + color + ';color:#fff;padding:14px 16px;font-weight:600;font-size:15px;display:flex;justify-content:space-between;align-items:center}' +
    '.head button{background:none;border:0;color:#fff;font-size:22px;cursor:pointer;line-height:1}' +
    '.log{flex:1;overflow-y:auto;padding:14px;display:flex;flex-direction:column;gap:8px;background:#f6f7f8}' +
    '.m{max-width:85%;padding:9px 12px;border-radius:14px;font-size:14px;line-height:1.4;white-space:pre-wrap;word-wrap:break-word}' +
    '.bot{background:#fff;color:#1c1c1c;align-self:flex-start;border:1px solid #e4e6e8}' +
    '.you{background:' + color + ';color:#fff;align-self:flex-end}' +
    '.wait{opacity:.6}' +
    'form{display:flex;gap:8px;padding:10px;border-top:1px solid #e4e6e8;background:#fff}' +
    'input{flex:1;border:1px solid #d5d8db;border-radius:20px;padding:10px 14px;font-size:14px;outline:none}' +
    'input:focus{border-color:' + color + '}' +
    'form button{border:0;background:' + color + ';color:#fff;border-radius:20px;padding:0 16px;font-size:14px;cursor:pointer}' +
    '.foot{font-size:11px;color:#8a8f94;text-align:center;padding:0 0 8px;background:#fff}' +
    '</style>' +
    '<div class="panel" part="panel"><div class="head"><span></span><button aria-label="Fermer">×</button></div>' +
    '<div class="log" aria-live="polite"></div>' +
    '<form><input maxlength="800" placeholder="Écrivez votre question…" aria-label="Votre question"><button>Envoyer</button></form>' +
    '<div class="foot">Assistant automatique · les réponses peuvent contenir des erreurs</div></div>' +
    '<button class="btn" aria-label="Ouvrir la discussion"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M4 4h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H8l-4 4V6a2 2 0 0 1 2-2z"/></svg></button>';

  var panel = root.querySelector(".panel");
  var log = root.querySelector(".log");
  var input = root.querySelector("input");
  root.querySelector(".head span").textContent = title;

  function add(text, who) {
    var d = document.createElement("div");
    d.className = "m " + who;
    d.textContent = text;
    log.appendChild(d);
    log.scrollTop = log.scrollHeight;
    return d;
  }
  function toggle(open) {
    panel.classList.toggle("open", open);
    if (open && !log.children.length) add("Bonjour ! Posez-moi votre question : horaires, tarifs, accès, réservation…", "bot");
    if (open) input.focus();
  }
  root.querySelector(".btn").onclick = function () { toggle(!panel.classList.contains("open")); };
  root.querySelector(".head button").onclick = function () { toggle(false); };
  root.querySelector("form").onsubmit = function (e) {
    e.preventDefault();
    var q = input.value.trim();
    if (!q) return;
    input.value = "";
    add(q, "you");
    history.push({ role: "user", content: q });
    var wait = add("…", "bot wait");
    fetch(api, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ site: site, messages: history }),
    })
      .then(function (r) { return r.json(); })
      .then(function (d) {
        var a = d.answer || "Désolé, je n'ai pas pu répondre. Réessayez dans un instant.";
        wait.remove();
        add(a, "bot");
        history.push({ role: "assistant", content: a });
      })
      .catch(function () {
        wait.remove();
        add("Désolé, la connexion a échoué. Réessayez dans un instant.", "bot");
        history.pop();
      });
  };

  document.body.appendChild(host);
  if (startOpen) toggle(true);
})();
