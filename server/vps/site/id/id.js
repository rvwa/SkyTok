// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// SkyID site (20.12). Every piece of text from the server goes in as text (h() below), never as HTML.
"use strict";
(() => {
  const $ = (s) => document.querySelector(s);
  const app = $("#app");
  const SVG = "http://www.w3.org/2000/svg";

  // ---- DOM helper ------------------------------------------------------------------------------------------------------
  function h(tag, attrs, ...kids) {
    const el = document.createElement(tag);
    for (const [k, v] of Object.entries(attrs || {})) {
      if (v === false || v == null) continue;
      if (k === "class") el.className = v;
      else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
      else el.setAttribute(k, v === true ? "" : v);
    }
    for (const c of kids.flat()) if (c != null && c !== false) el.append(c.nodeType ? c : document.createTextNode(String(c)));
    return el;
  }
  const ICONS = {
    telegram: '<path fill="currentColor" d="M21.9 4.6 18.8 19c-.2 1-.8 1.3-1.7.8l-4.6-3.4-2.2 2.1c-.3.3-.5.5-1 .5l.3-4.7 8.6-7.8c.4-.3-.1-.5-.6-.2L6.9 13 2.3 11.6c-1-.3-1-1 .2-1.5L20.5 3.2c.8-.3 1.6.2 1.4 1.4z"/>',
    google: '<path fill="#4285F4" d="M21.6 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.4a4.6 4.6 0 0 1-2 3v2.5h3.2c1.9-1.7 3-4.3 3-7.3z"/><path fill="#34A853" d="M12 22c2.7 0 5-.9 6.6-2.4l-3.2-2.5c-.9.6-2 1-3.4 1-2.6 0-4.8-1.8-5.6-4.1H3.1v2.6A10 10 0 0 0 12 22z"/><path fill="#FBBC05" d="M6.4 14a6 6 0 0 1 0-3.9V7.5H3.1a10 10 0 0 0 0 9z"/><path fill="#EA4335" d="M12 6c1.5 0 2.8.5 3.8 1.5l2.8-2.8A10 10 0 0 0 3.1 7.5l3.3 2.6C7.2 7.8 9.4 6 12 6z"/>',
    heart: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"/>',
    copy: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M9 9h10v11H9zM5 15V4h10"/>',
    pencil: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4"/>',
    tiktok: '<path fill="currentColor" d="M16.6 5.8A4.3 4.3 0 0 1 15.5 3h-3.1v12.4a2.6 2.6 0 1 1-2.6-2.6c.3 0 .5 0 .8.1V9.7a5.7 5.7 0 1 0 4.9 5.7V9.1a7.3 7.3 0 0 0 4.3 1.4V7.4a4.3 4.3 0 0 1-3.2-1.6z"/>',
    device: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M7 3h10v18H7zM11 18h2"/>',
    shield: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M12 3l8 3v6c0 4.4-3.4 8.2-8 9-4.6-.8-8-4.6-8-9V6z"/>',
    sky: '<path fill="currentColor" d="M7.5 19a5 5 0 0 1-.9-9.92A6 6 0 0 1 18.2 9a4.5 4.5 0 0 1-.7 10z"/>',
    camera: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5" fill="none" stroke="currentColor" stroke-width="2"/>',
    swap: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M8 20V5M4 9l4-4 4 4M16 4v15M12 15l4 4 4-4"/>',
    apps: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z"/>',
    pause: '<circle cx="12" cy="12" r="9" fill="none" stroke="currentColor" stroke-width="2"/><path stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M10 9v6M14 9v6"/>',
    trash: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6"/>',
    idcard: '<path fill="none" stroke="currentColor" stroke-width="2" stroke-linejoin="round" d="M3 5h18v14H3z"/><circle cx="8.5" cy="11" r="2" fill="currentColor"/><path stroke="currentColor" stroke-width="2" stroke-linecap="round" d="M5.5 16c.6-1.6 1.6-2.3 3-2.3s2.4.7 3 2.3M14 10h4M14 14h3"/>',
  };
  function icon(name) { const s = document.createElementNS(SVG, "svg"); s.setAttribute("viewBox", "0 0 24 24"); s.setAttribute("aria-hidden", "true"); s.innerHTML = ICONS[name]; return s; }

  // ---- API -------------------------------------------------------------------------------------------------------------
  async function api(method, path, body, raw) {
    const init = { method, credentials: "same-origin", headers: {} };
    if (method !== "GET") init.headers["x-skyid"] = "1";
    if (raw) { init.body = raw; init.headers["content-type"] = raw.type || "application/octet-stream"; }
    else if (body !== undefined) { init.body = JSON.stringify(body); init.headers["content-type"] = "application/json"; }
    let r;
    try { r = await fetch("/id/api" + path, init); } catch { return { status: 0, body: { message: "Нет связи с сервером. Проверьте интернет." } }; }
    let j = {};
    try { j = await r.json(); } catch {}
    return { status: r.status, body: j };
  }
  const say = (msg) => { const s = $("#snack"); s.textContent = msg; s.hidden = false; clearTimeout(say.t); say.t = setTimeout(() => { s.hidden = true; }, 3200); };

  // ---- theme: system first, the choice remembered ----------------------------------------------------------------------
  function applyTheme(t) {
    if (t) document.documentElement.setAttribute("data-theme", t); else document.documentElement.removeAttribute("data-theme");
    const eff = t || (matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light");
    for (const b of document.querySelectorAll("[data-theme-set]")) b.setAttribute("aria-pressed", String(b.dataset.themeSet === eff));
  }
  const q = new URLSearchParams(location.search);
  // 20.12: the site lives on id.skytok.site (/, /link/<code>) and still answers on skytok.site/id/… — one path for both
  const PATH = location.pathname.replace(/^\/id(?=\/|$)/, "") || "/";
  if (q.get("theme") === "dark" || q.get("theme") === "light") localStorage.setItem("skyid.theme", q.get("theme"));
  applyTheme(localStorage.getItem("skyid.theme"));
  for (const b of document.querySelectorAll("[data-theme-set]")) b.addEventListener("click", () => { localStorage.setItem("skyid.theme", b.dataset.themeSet); applyTheme(b.dataset.themeSet); });
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", () => applyTheme(localStorage.getItem("skyid.theme")));

  // services menu
  const menuBtn = $("#services"), menu = $("#menu");
  menuBtn.addEventListener("click", () => { const open = menu.hidden; menu.hidden = !open; menuBtn.setAttribute("aria-expanded", String(open)); if (open) menu.querySelector("a").focus(); });
  document.addEventListener("click", (e) => { if (!menu.hidden && !menu.contains(e.target) && !menuBtn.contains(e.target)) { menu.hidden = true; menuBtn.setAttribute("aria-expanded", "false"); } });
  document.addEventListener("keydown", (e) => { if (e.key === "Escape" && !menu.hidden) { menu.hidden = true; menuBtn.setAttribute("aria-expanded", "false"); menuBtn.focus(); } });

  // ---- dialog with focus return ----------------------------------------------------------------------------------------
  const dialog = $("#dialog"), modal = $("#modal");
  let back = null;
  function openModal(...kids) {
    if (!dialog.open) back = document.activeElement;
    modal.replaceChildren(...kids.filter((k) => k != null && k !== false));
    modal.scrollTop = 0;
    if (!dialog.open) dialog.showModal();
    const first = modal.querySelector("input, textarea, button");
    if (first) first.focus();
  }
  function closeModal() { dialog.close(); }
  dialog.addEventListener("close", () => { if (back && back.focus) back.focus(); });
  dialog.addEventListener("click", (e) => { if (e.target === dialog) closeModal(); });

  const initials = (a) => ((a.name || a.username || "?").trim().split(/\s+/).map((w) => w[0]).join("").slice(0, 2) || "?").toUpperCase();
  function avatar(a, cls = "") {
    const el = h("span", { class: "ava " + cls, "aria-hidden": "true" });
    if (a.avatar) el.append(h("img", { src: a.avatar, alt: "" })); else el.textContent = initials(a);
    return el;
  }

  // ---- sign-in ---------------------------------------------------------------------------------------------------------
  // where to come back after a first sign-in: an unfinished link from the mod, or an app's consent screen
  const BACK_OK = /^\/id\/(?:link\/[a-z0-9]{16}|authorize\?[^#\s]{1,1500})$/;
  const backHere = () => (/^\/link\/[a-z0-9]{16}$/.test(PATH) ? "/id" + PATH : PATH === "/authorize" ? "/id/authorize" + location.search : null);
  let poll = null;
  function stopPoll() { if (poll) { clearTimeout(poll); poll = null; } }

  // 22.12: the TikTok a link from the mod is for, on the sign-in and setup pages (like the reference's ID)
  const LINK = /^\/link\/([a-z0-9]{16})$/.exec(PATH)?.[1] || /^\/id\/link\/([a-z0-9]{16})$/.exec(new URLSearchParams(location.search).get("back") || "")?.[1] || null;
  let linkCard = null;
  async function linkTarget() {
    if (!LINK) return null;
    if (!linkCard) { const r = await api("GET", "/link/" + LINK + "/card"); linkCard = r.status === 200 ? r.body : { state: "missing" }; }
    if (linkCard.state !== "pending") return null;
    const t = linkCard;
    return h("div", { class: "card linkcard appear" }, avatar({ name: t.nick || t.handle, avatar: t.avatar }, "sq"),
      h("div", { class: "txt" }, h("div", { class: "t" }, t.nick || "@" + t.handle), h("div", { class: "s" }, `Привязка TikTok (@${t.handle})`)));
  }

  let providers = null;
  async function loginView(message) {
    stopPoll();
    $("#signout").hidden = true;
    if (!providers) { const r = await api("GET", "/providers"); providers = r.status === 200 ? r.body : { telegram: true, google: false }; }
    const card = h("div", { class: "card appear" });
    const buttons = h("div", { class: "stack" },
      h("button", { class: "btn filled press", type: "button", onclick: () => telegram("login", card, () => loginView()) }, icon("telegram"), "Войти через Telegram"),
      !providers.google ? null : h("a", { class: "btn tonal press", href: "/id/auth/google?purpose=login" + (backHere() ? "&back=" + encodeURIComponent(backHere()) : "") }, icon("google"), "Войти через Google"));
    card.append(buttons);
    const target = await linkTarget();
    if (target) sessionStorage.setItem("skyid.linkflow", LINK);
    app.replaceChildren(h("div", { class: "col" },
      h("section", { class: "banner appear" }, h("h1", {}, "Войдите в SkyID"),
        h("p", {}, target ? "Используйте свой аккаунт SkyStore или создайте новый. После входа TikTok привяжется и выдастся значок."
          : "Один аккаунт для SkyStore, SkyTok и сервисов Sky. Нет аккаунта — он создастся при первом входе.")),
      message && !target ? h("p", { class: "alert appear", role: "alert" }, message) : null,
      target, card));
  }

  // «Открываем Telegram…» → «Подтвердите вход в Telegram» with Start, open again, cancel. purpose: login | add.
  async function telegram(purpose, host, cancelled) {
    stopPoll();
    const r = await api("POST", "/login/telegram", { purpose });
    if (r.status !== 200) { say(r.body.message || "Не получилось начать вход."); return; }
    const { attempt, url } = r.body;
    const opening = h("div", { class: "wait" }, h("div", { class: "spinner", "aria-hidden": "true" }), h("h2", {}, "Открываем Telegram…"));
    host.replaceChildren(opening);
    window.open(url, "_blank", "noopener");
    setTimeout(() => {
      if (!host.contains(opening)) return;
      host.replaceChildren(h("div", { class: "wait" },
        h("h2", {}, "Подтвердите вход в Telegram"),
        h("p", {}, "В чате с ботом нажмите «Start». Эта страница продолжит сама."),
        h("div", { class: "spinner", "aria-hidden": "true" }),
        h("div", { class: "stack" },
          h("a", { class: "btn tonal press", href: url, target: "_blank", rel: "noopener" }, icon("telegram"), "Открыть бота ещё раз"),
          h("button", { class: "btn text press", type: "button", onclick: async () => { stopPoll(); await api("POST", `/login/telegram/${attempt}/cancel`); cancelled(); } }, "Отмена"))));
    }, 900);
    const tick = async () => {
      const p = await api("GET", `/login/telegram/${attempt}`);
      const st = p.body.state;
      if (st === "pending") { poll = setTimeout(tick, 2000); return; }
      stopPoll();
      if (st === "done") {
        if (purpose === "add") { say("Telegram подключён"); route(); return; }
        if (p.body.created) history.replaceState(null, "", "/id/?setup=1" + (backHere() ? "&back=" + encodeURIComponent(backHere()) : ""));
        route();
        return;
      }
      if (st === "error") { say(p.body.message || "Не получилось подключить Telegram."); cancelled(); return; }
      if (st === "expired") { say("Время на вход вышло. Попробуйте ещё раз."); cancelled(); return; }
      cancelled();
    };
    poll = setTimeout(tick, 2000);
  }

  // ---- «Настрой свой SkyID» ----------------------------------------------------------------------------------------------
  function setupView(me, after) {
    const a = me.account;
    const name = h("input", { class: "input", id: "f-name", maxlength: "40", value: a.name || "", autocomplete: "name", required: true });
    const user = h("input", { class: "input", id: "f-user", maxlength: "20", value: a.username || "", autocomplete: "username", autocapitalize: "none", spellcheck: "false", required: true });
    const userHint = h("span", { class: "hint", id: "f-user-hint" }, "3–20 символов: латиница, цифры, точка, подчёркивание.");
    user.setAttribute("aria-describedby", "f-user-hint");
    const pic = avatar(a, "big sq");
    const file = h("input", { type: "file", accept: "image/png,image/jpeg,image/webp", class: "sr", id: "f-pic" });
    const err = h("p", { class: "alert", role: "alert", hidden: true });
    let check = 0;
    user.addEventListener("input", () => {
      user.value = user.value.toLowerCase().replace(/^@/, "");
      const n = ++check;
      clearTimeout(user.t);
      user.t = setTimeout(async () => {
        if (!user.value) return;
        const r = await api("GET", "/username/" + encodeURIComponent(user.value));
        if (n !== check) return;
        userHint.className = "hint " + (r.body.free ? "good" : "bad");
        userHint.textContent = r.body.free ? `@${user.value} свободен` : (r.body.message || "Занято");
        user.setAttribute("aria-invalid", String(!r.body.free));
      }, 350);
    });
    file.addEventListener("change", async () => {
      const f = file.files[0];
      if (!f) return;
      if (f.size > 4 * 1024 * 1024) { say("Картинка больше 4 МБ."); return; }
      const r = await api("PUT", "/avatar", undefined, f);
      if (r.status !== 200) { say(r.body.message || "Не получилось загрузить."); return; }
      pic.replaceChildren(h("img", { src: r.body.avatar, alt: "" }));
    });
    const save = h("button", { class: "btn filled press", type: "submit" }, LINK ? "Сохранить и привязать TikTok" : "Сохранить");
    const form = h("form", { class: "card stack appear", onsubmit: async (e) => {
      e.preventDefault();
      err.hidden = true; save.disabled = true;
      const r = await api("POST", "/setup", { name: name.value, username: user.value });
      save.disabled = false;
      if (r.status !== 200) { err.textContent = r.body.message || "Не получилось сохранить."; err.hidden = false; (r.body.field === "name" ? name : user).focus(); return; }
      after();
    } },
      h("div", { class: "avatar-pick" }, pic, h("div", { class: "stack" },
        h("label", { class: "btn tonal small press", for: "f-pic" }, "Выбрать аватарку"), file,
        h("span", { class: "hint" }, "PNG, JPG или WebP до 4 МБ"))),
      h("div", { class: "field" }, h("label", { for: "f-name" }, "Отображаемое имя"), name),
      h("div", { class: "field" }, h("label", { for: "f-user" }, "Юзернейм"), h("div", { class: "prefix" }, h("span", { "aria-hidden": "true" }, "@"), user), userHint),
      err, save);
    const col = h("div", { class: "col" },
      h("section", { class: "banner appear" }, h("h1", {}, "Настрой свой SkyID"),
        h("p", {}, `Номер ${a.sky_id} уже ваш. Этот профиль появится в SkyStore, SkyTok и других сервисах Sky.`)),
      form);
    app.replaceChildren(col);
    linkTarget().then((t) => { if (t) col.insertBefore(t, form); });
  }

  let TAB = ["awards"].includes(location.hash.slice(1)) ? location.hash.slice(1) : "profile";
  // ---- the cabinet -----------------------------------------------------------------------------------------------------
  const when = (iso) => { try { return new Date(iso).toLocaleString("ru-RU", { day: "numeric", month: "long", hour: "2-digit", minute: "2-digit" }); } catch { return iso; } };
  // 22.12: icons sit bare in the accent colour, only a TikTok gets a tile (as on the reference ID)
  const row = (ico, title, sub, act) => h("div", { class: "row" }, ico ? h("span", { class: ico === "tiktok" || ico.nodeType ? "ico tile" : "ico" }, ico.nodeType ? ico : icon(ico)) : null,
    h("div", { class: "txt" }, h("div", { class: "t" }, title), sub ? h("div", { class: "s" }, sub) : null), act ? h("div", { class: "act" }, act) : null);
  const section = (title, extra, ...rows) => h("section", { class: "section appear" }, h("h2", {}, title, extra ? h("small", {}, extra) : null), h("div", { class: "group" }, ...rows));
  const confirmModal = (title, text, okText, danger, onOk) => openModal(h("h2", {}, title), h("p", { class: "note" }, text),
    h("div", { class: "actions" }, h("button", { class: "btn text small press", type: "button", onclick: closeModal }, "Отмена"),
      h("button", { class: `btn ${danger ? "danger" : "filled"} small press`, type: "button", onclick: async () => { closeModal(); await onOk(); } }, okText)));

  function editModal(me) {
    const a = me.account;
    const name = h("input", { class: "input", id: "e-name", maxlength: "40", value: a.name || "" });
    const user = h("input", { class: "input", id: "e-user", maxlength: "20", value: a.username || "", autocapitalize: "none", spellcheck: "false" });
    const bio = h("textarea", { class: "input", id: "e-bio", maxlength: "300", placeholder: "Пара слов о себе" });
    bio.value = a.bio || "";
    const count = h("span", { class: "hint" }, `${bio.value.length} / 300`);
    bio.addEventListener("input", () => { count.textContent = `${bio.value.length} / 300`; });
    const err = h("p", { class: "alert", role: "alert", hidden: true });
    const file = h("input", { type: "file", accept: "image/png,image/jpeg,image/webp", class: "sr", id: "e-pic" });
    file.addEventListener("change", async () => {
      const f = file.files[0];
      if (!f) return;
      if (f.size > 4 * 1024 * 1024) { err.textContent = "Картинка больше 4 МБ."; err.hidden = false; return; }
      const r = await api("PUT", "/avatar", undefined, f);
      if (r.status !== 200) { err.textContent = r.body.message || "Не получилось загрузить."; err.hidden = false; return; }
      say("Фото обновлено");
    });
    const pic = avatar(a, "big sq");
    file.addEventListener("change", () => { const f = file.files[0]; if (f && f.size <= 4 * 1024 * 1024) pic.replaceChildren(h("img", { src: URL.createObjectURL(f), alt: "" })); });
    openModal(h("div", { class: "modal-head" }, h("h2", {}, "Редактировать профиль"), h("button", { class: "round press", type: "button", "aria-label": "Закрыть", onclick: closeModal }, "✕")),
      h("div", { class: "avatar-pick" }, pic, h("div", { class: "stack" }, h("label", { class: "btn tonal small press", for: "e-pic" }, "Загрузить фото"), file,
        a.avatar ? h("button", { class: "btn text small press", type: "button", onclick: async () => { await api("DELETE", "/avatar"); say("Фото убрано"); pic.replaceChildren(initials(a)); } }, "Убрать фото") : null)),
      h("div", { class: "field" }, h("label", { for: "e-name" }, "Отображаемое имя"), name),
      h("div", { class: "field" }, h("label", { for: "e-user" }, "Юзернейм"), h("div", { class: "prefix" }, h("span", { "aria-hidden": "true" }, "@"), user)),
      h("div", { class: "field" }, h("label", { for: "e-bio" }, "О себе"), bio, count),
      err,
      h("div", { class: "actions" }, h("button", { class: "btn outlined small press", type: "button", onclick: closeModal }, "Отмена"),
        h("button", { class: "btn filled small press", type: "button", onclick: async () => {
          const r = await api("POST", "/profile", { name: name.value, username: user.value.toLowerCase().replace(/^@/, ""), bio: bio.value });
          if (r.status !== 200) { err.textContent = r.body.message || "Не получилось сохранить."; err.hidden = false; return; }
          closeModal(); say("Сохранено"); route();
        } }, "Сохранить")));
  }

  function deleteModal(me) {
    const a = me.account;
    if (!me.recent_auth) {
      confirmModal("Нужен повторный вход", "Чтобы удалить аккаунт, войдите ещё раз: выйдите и войдите тем же способом.", "Выйти", false,
        async () => { await api("POST", "/logout"); route(); });
      return;
    }
    const typed = h("input", { class: "input", id: "d-user", autocapitalize: "none", spellcheck: "false", placeholder: "@" + (a.username || "") });
    const err = h("p", { class: "alert", role: "alert", hidden: true });
    openModal(h("h2", {}, "Удалить SkyID?"),
      h("ul", { class: "note" },
        h("li", {}, "Вход в SkyStore и на сайт через этот SkyID закроется."),
        h("li", {}, "Привязанные TikTok отвяжутся, значок SkyID с них снимется."),
        h("li", {}, "Покупки и донаты останутся за этим номером и не перейдут другому ID."),
        h("li", {}, `Номер ${a.sky_id} больше никому не достанется.`)),
      h("div", { class: "field" }, h("label", { for: "d-user" }, "Введите свой @username"), typed), err,
      h("div", { class: "actions" }, h("button", { class: "btn text small press", type: "button", onclick: closeModal }, "Отмена"),
        h("button", { class: "btn danger small press", type: "button", onclick: async () => {
          const r = await api("POST", "/delete", { username: typed.value });
          if (r.status !== 200) { err.textContent = r.body.message || "Не получилось удалить."; err.hidden = false; return; }
          closeModal(); loginView("Аккаунт удалён.");
        } }, "Удалить навсегда")));
  }

  const STATE = { awaiting_payment: "Ждём оплату", processing: "Выдаём", granted: "Выдано", cancelled: "Отменён", failed: "На сверке", refunded: "Возврат" };
  async function donationsInto(sec) {
    const r = await api("GET", "/donations");
    const group = sec.querySelector(".group");
    if (r.status !== 200) { group.replaceChildren(row(null, "Не получилось загрузить", "Обновите страницу чуть позже.")); return; }
    const d = r.body;
    const rows = d.rights.map((x) => row("heart", x.title, x.active ? (x.until ? `До ${when(x.until)}` : `Навсегда · с ${when(x.since)}`) : "Не действует"));
    for (const o of d.orders) {
      const gift = o.mine ? ` · подарок ${o.recipient.username ? "@" + o.recipient.username : "ID " + o.recipient.sky_id}` : "";
      rows.push(row(null, `${o.title} · ${o.amount_rub} ₽`, `${STATE[o.status] || o.status} · ${when(o.created)}${gift}`));
    }
    if (!rows.length) rows.push(h("div", { class: "row empty" }, h("div", { class: "txt" }, h("div", { class: "t" }, "Донатов пока нет"),
      h("div", { class: "s" }, "Supporter за донат принадлежит SkyID и виден на всех привязанных TikTok."))));
    group.replaceChildren(...rows);
  }

  function cabinet(me) {
    const a = me.account;
    $("#signout").hidden = false;
    const tt = me.tiktok;
    const parts = [], prof = [];
    if (a.status === "deactivated") {
      parts.push(h("div", { class: "card restore appear stack" }, h("strong", {}, "Аккаунт отключён"),
        h("p", { class: "note" }, "Профиль сохранён, но SkyStore и сервисы его не видят."),
        h("button", { class: "btn filled press", type: "button", onclick: async () => { await api("POST", "/reactivate"); say("Аккаунт восстановлен"); route(); } }, "Восстановить")));
    }
    // 22.12 (owner: «как там, вместе с дизайном»): a square avatar with a camera, «@user · ID · с даты», «Изменить»
    const camFile = h("input", { type: "file", accept: "image/png,image/jpeg,image/webp", class: "sr", id: "h-pic" });
    camFile.addEventListener("change", async () => {
      const f = camFile.files[0];
      if (!f) return;
      if (f.size > 4 * 1024 * 1024) { say("Картинка больше 4 МБ."); return; }
      const r = await api("PUT", "/avatar", undefined, f);
      if (r.status !== 200) { say(r.body.message || "Не получилось загрузить."); return; }
      say("Фото обновлено"); route();
    });
    const since = a.created ? (() => { try { return "с " + new Date(a.created).toLocaleDateString("ru-RU", { day: "numeric", month: "short", year: "numeric" }); } catch { return null; } })() : null;
    parts.push(h("section", { class: "profile appear" },
      h("div", { class: "hero-top" },
        h("div", { class: "ava-wrap" }, avatar(a, "big sq"),
          a.status === "active" ? h("label", { class: "cam press", for: "h-pic", "aria-label": "Сменить фото", title: "Сменить фото" }, icon("camera")) : null, camFile),
        h("div", { class: "who" }, h("h1", {}, a.name || a.username),
          h("span", { class: "handle" }, "@" + a.username, " · ", h("button", { class: "idlink press", type: "button", "aria-label": `Скопировать SkyID ${a.sky_id}`,
            onclick: async () => { try { await navigator.clipboard.writeText(String(a.sky_id)); say("SkyID скопирован"); } catch { say(String(a.sky_id)); } } }, `ID ${a.sky_id}`), since ? " · " + since : ""),
          a.bio ? h("p", { class: "bio" }, a.bio) : null,
          h("span", { class: "summary" }, `Аккаунтов TikTok: ${tt.length}`))),
      a.status === "active" ? h("button", { class: "pill press", type: "button", onclick: () => editModal(me) }, icon("pencil"), "Изменить") : null));

    // TikTok
    const countsOf = {};
    const ttRows = tt.length ? tt.map((t) => row(t.avatar ? h("img", { src: t.avatar, alt: "", class: "ava sm" }) : "tiktok", t.nick || "@" + t.handle,
      [(t.handle ? "@" + t.handle + " · " : "") + "ID " + t.uid, countsOf[t.uid] = h("span", { class: "counts" })],
      h("button", { class: "btn outlined small press", type: "button", onclick: () => confirmModal("Отвязать TikTok?", `Значок SkyID снимется с @${t.handle || t.uid}. Донаты и покупки останутся у SkyID.`, "Отвязать", true,
        async () => { const r = await api("DELETE", "/tiktok/" + t.uid); say(r.status === 200 ? "Отвязано" : (r.body.message || "Не получилось")); route(); }) }, "Отвязать")))
      : [h("div", { class: "row empty" }, h("div", { class: "txt" }, h("div", { class: "t" }, "Пока нет привязанных TikTok"),
        h("div", { class: "s" }, "В SkyTok откройте Профиль → «Привязать к SkyID». Мод откроет эту страницу с заявкой.")))];
    const canMove = tt.length >= 2;
    const moveBtn = h("button", { class: "btn tonal small press", type: "button", disabled: !canMove, onclick: async () => {
      const c = await loadCollection(true);
      if (!c.ok) { say(c.message); return; }
      transferModal(c.data, () => { collectionCache = null; route(); });
    } }, "Перенести");
    if (tt.length) ttRows.push(row("swap", "Перенести значки, рамки и шрифты",
      canMove ? "Между вашими TikTok в этом SkyID. Значок SkyID останется на обоих." : "Привяжите второй аккаунт TikTok, чтобы переносить предметы", moveBtn));
    prof.push(section("Аккаунты TikTok", `Всего: ${tt.length}`, ...ttRows));
    if (tt.length) loadCollection().then((c) => {
      if (!c.ok) return;
      for (const t of c.data.tiktoks) {
        const el = countsOf[t.uid];
        if (!el) continue;
        const n = (k) => t.items.filter((x) => x.kind === k).length;
        el.replaceChildren(h("b", {}, `Значков: ${n("badge")}`), h("b", {}, `Рамок: ${n("frame")}`), h("b", {}, `Шрифтов: ${n("font")}`));
      }
    });

    // donations (part 7): rights first, then the orders; filled when the list comes
    const dons = section("Мои донаты", null, h("div", { class: "row empty" }, h("div", { class: "txt" }, h("div", { class: "s" }, "Загружаем…"))));
    prof.push(dons);
    donationsInto(dons);

    // sign-in methods
    const has = Object.fromEntries(me.methods.map((m) => [m.provider, m]));
    const methodRows = me.providers.filter((p) => has[p.id] || p.available).map((p) => {
      const m = has[p.id];
      const other = me.methods.find((x) => x.provider !== p.id);
      const act = m
        ? (me.methods.length > 1
          ? h("button", { class: "btn outlined small press", type: "button", onclick: () => confirmModal(`Отключить ${p.title}?`, `Входить можно будет только через ${other.title}${other.label ? " (" + other.label + ")" : ""}.`, "Отвязать", true,
            async () => { const r = await api("DELETE", "/methods/" + p.id); say(r.status === 200 ? "Отвязано" : (r.body.message || "Не получилось")); route(); }) }, "Отвязать")
          : h("button", { class: "btn outlined small press", type: "button", disabled: true, title: "Это единственный способ входа" }, "Отвязать"))
        : (p.id === "google"
          ? h("a", { class: "btn tonal small press", href: "/id/auth/google?purpose=add" }, "Добавить")
          : h("button", { class: "btn tonal small press", type: "button", onclick: () => { const box = h("div", { class: "stack" }); openModal(h("h2", {}, "Подключить Telegram"), box); telegram("add", box, closeModal); } }, "Добавить"));
      return row(p.id, p.title, m ? (m.label || "Подключён") : "Не подключён", act);
    });
    prof.push(section("Способы входа", `${me.methods.length} из 2`, ...methodRows));

    // services and sessions: one row per service, the devices behind «Активные сессии»
    const sessList = h("div", { class: "group sub", hidden: true }, ...me.sessions.list.map((x) => row("device", x.current ? "Это устройство" : (x.kind === "store" ? "SkyStore" : "Браузер"),
      `${x.agent ? x.agent.split(")")[0].split("(").pop() + " · " : ""}последний вход ${when(x.seen)}`,
      x.current ? null : h("button", { class: "btn outlined small press", type: "button", onclick: async () => { await api("DELETE", "/sessions/" + x.id); route(); } }, "Выйти"))));
    const sessToggle = h("button", { class: "rowlink press", type: "button", "aria-expanded": "false", onclick: () => {
      sessList.hidden = !sessList.hidden; sessToggle.setAttribute("aria-expanded", String(!sessList.hidden)); } },
      h("span", { class: "ico" }, icon("device")), h("span", { class: "txt" }, h("span", { class: "t" }, "Активные сессии"), h("span", { class: "s" }, `Всего устройств: ${me.sessions.count} · показать`)));
    const service = (title, sub) => row("apps", title, sub, h("span", { class: "s" }, "Единый вход"));
    prof.push(h("section", { class: "section appear" }, h("h2", {}, "Сервисы Sky и сессии"), h("div", { class: "group" },
      service("SkyStore", "Магазин приложений и патчер"), service("SkyTok", "Мод TikTok для iOS"), service("SkyClient", "Приложение из SkyStore"),
      h("div", { class: "row" }, sessToggle, h("div", { class: "act" }, h("button", { class: "btn outlined small press", type: "button", disabled: me.sessions.count < 2,
        onclick: () => confirmModal("Выйти везде?", "Все остальные устройства выйдут из SkyID.", "Выйти везде", false,
          async () => { await api("POST", "/sessions/logout-all"); say("Готово"); route(); }) }, "Выйти везде"))), sessList)));

    // management
    prof.push(section("Управление аккаунтом", null,
      a.status === "active"
        ? row("pause", "Отключить аккаунт", "Временно отключить вход без удаления данных",
          h("button", { class: "btn tonal small press", type: "button", onclick: () => confirmModal("Отключить SkyID?", "SkyStore и сервисы перестанут видеть аккаунт. Вернуть можно здесь же.", "Отключить", true,
            async () => { await api("POST", "/deactivate"); route(); }) }, "Отключить"))
        : null,
      (() => { const r = row("trash", "Удалить аккаунт", "Удалить SkyID, сессии и отвязать все TikTok. Нужен повторный вход и ваш @username.",
        h("button", { class: "btn danger-tonal small press", type: "button", onclick: () => deleteModal(me) }, "Удалить")); r.querySelector(".ico").classList.add("danger"); return r; })()));
    const panels = { profile: prof, awards: null };
    const tabs = [["profile", "Профиль"], ["awards", "Значки и награды"]];
    const panel = h("div", { id: "panel", role: "tabpanel" });
    const awardsCount = h("span", { class: "count" });
    const bar = h("div", { class: "tabs appear", role: "tablist", "aria-label": "Разделы SkyID" }, ...tabs.map(([id, title]) =>
      h("button", { class: "tab press", type: "button", role: "tab", id: "tab-" + id, "aria-controls": "panel", "aria-selected": "false",
        onclick: () => show(id) }, title, id === "awards" ? awardsCount : null)));
    bar.addEventListener("keydown", (e) => {
      if (e.key !== "ArrowRight" && e.key !== "ArrowLeft") return;
      const ids = tabs.map((t) => t[0]), at = ids.indexOf(TAB);
      show(ids[(at + (e.key === "ArrowRight" ? 1 : ids.length - 1)) % ids.length]);
      $("#tab-" + TAB).focus();
    });
    function show(id) {
      TAB = id;
      history.replaceState(null, "", location.pathname + location.search + (id === "profile" ? "" : "#" + id));
      for (const b of bar.querySelectorAll(".tab")) { const on = b.id === "tab-" + id; b.setAttribute("aria-selected", String(on)); b.tabIndex = on ? 0 : -1; }
      panel.setAttribute("aria-labelledby", "tab-" + id);
      if (id === "profile") panel.replaceChildren(...panels.profile.filter(Boolean));
      else awardsTab(me, panel, awardsCount);
    }
    app.replaceChildren(...parts, bar, panel);
    show(TAB);
    // the counter on the tab, before the tab is opened
    if (TAB !== "awards") loadCollection().then((c) => { if (c.ok) awardsCount.textContent = String(totalItems(c.data)); });
  }

  // ---- «Значки и награды» (part 5) -----------------------------------------------------------------------------------
  const KINDS = [["badge", "Значки"], ["frame", "Рамки аватарки"], ["font", "Шрифты ника"]];
  const KIND_ONE = { badge: "значок", frame: "рамка", font: "шрифт" };
  let collectionCache = null;
  async function loadCollection(fresh) {
    if (collectionCache && !fresh) return collectionCache;
    const r = await api("GET", "/collection");
    collectionCache = r.status === 200 ? { ok: true, data: r.body } : { ok: false, message: r.body.message || "Не получилось загрузить коллекцию." };
    if (!collectionCache.ok) { const c = collectionCache; collectionCache = null; return c; }
    return collectionCache;
  }
  const totalItems = (d) => d.tiktoks.reduce((n, t) => n + t.items.length, 0);
  const handleOf = (t) => (t.handle ? "@" + t.handle : "UID " + t.uid);
  const loadedFonts = new Set();
  function fontSample(id) {
    const el = h("span", { class: "prev font", "aria-hidden": "true" }, "Aa");
    if (id === "*") return el;
    const fam = "skyfont-" + id;
    if (!loadedFonts.has(id)) {
      loadedFonts.add(id);
      try { const ff = new FontFace(fam, `url(/id/static/font/${id}.ttf)`); ff.load().then((x) => document.fonts.add(x)).catch(() => {}); } catch {}
    }
    el.style.fontFamily = `"${fam}", inherit`;
    return el;
  }
  function preview(it) {
    if (it.kind === "font") return fontSample(it.id);
    if (it.kind === "frame") return h("span", { class: "prev frame " + (it.id === "rays" ? "rays" : ""), "aria-hidden": "true" }, h("i", {}));
    if (it.img) { const im = h("img", { src: it.img, alt: "", width: "40", height: "40", loading: "lazy" }); return h("span", { class: "prev", "aria-hidden": "true" }, im); }
    const g = h("span", { class: "prev grad", "aria-hidden": "true" }, (it.title || "?").trim().slice(0, 1).toUpperCase());
    if (it.grad && it.grad.length) g.style.background = it.grad.length > 1 ? `linear-gradient(135deg, ${it.grad.join(", ")})` : it.grad[0];
    return g;
  }
  const dateOf = (iso) => { try { return new Date(iso).toLocaleDateString("ru-RU", { day: "numeric", month: "long", year: "numeric" }); } catch { return ""; } };
  // 22.12: compact plates like the reference's ID; the details (who gave it, when, what follows it) open on a tap
  function itemDetails(it, t) {
    const state = it.kind === "badge" ? (it.worn ? "Виден в профиле" : "Скрыт в профиле") : (it.worn ? "Надет" : "Не надет");
    openModal(h("div", { class: "detail-head" }, preview(it), h("h2", {}, it.title)),
      it.desc ? h("p", { class: "note" }, it.desc) : null,
      h("div", { class: "group" },
        row(null, "Аккаунт TikTok", handleOf(t)),
        row(null, "Состояние", state),
        row(null, "Откуда", [it.source.label, it.source.at ? dateOf(it.source.at) : null].filter(Boolean).join(" · ")),
        it.lock ? row(null, "Перенос", it.lock) : null),
      h("div", { class: "actions" }, h("button", { class: "btn filled small press", type: "button", onclick: closeModal }, "Понятно")));
  }
  function itemChip(it, t) {
    const fem = it.kind === "frame";
    const pill = it.worn ? h("span", { class: "pill-state on" }, fem ? "Надета" : "Надет") : h("span", { class: "pill-state" }, "Скрыт");
    const sub = it.source.type === "with" ? "со значком " + (it.follows || "").replace(/^badge:/, "") : null;
    return h("button", { class: "award press" + (it.worn ? "" : " off"), type: "button", onclick: () => itemDetails(it, t),
      "aria-label": `${it.title}, ${it.worn ? (fem ? "надета" : "надет") : "скрыт"}. Подробнее` },
      preview(it), h("span", { class: "txt" }, h("span", { class: "t" }, it.title), sub ? h("span", { class: "s" }, sub) : null), pill);
  }

  async function awardsTab(me, panel, counter) {
    panel.replaceChildren(h("div", { class: "wait appear" }, h("div", { class: "spinner", "aria-hidden": "true" }), h("p", {}, "Загружаем значки…")));
    const c = await loadCollection();
    if (TAB !== "awards") return;
    if (!c.ok) {
      panel.replaceChildren(h("div", { class: "card stack appear" }, h("p", { class: "alert", role: "alert" }, c.message),
        h("button", { class: "btn tonal press", type: "button", onclick: () => awardsTab(me, panel, counter) }, "Попробовать ещё раз")));
      return;
    }
    const d = c.data;
    counter.textContent = String(totalItems(d));
    if (!d.tiktoks.length) {
      panel.replaceChildren(h("div", { class: "card stack appear" }, h("strong", {}, "Нет привязанных TikTok"),
        h("p", { class: "note" }, "Значки, рамки и шрифты живут на аккаунтах TikTok. В SkyTok откройте Профиль → «Привязать к SkyID», и они появятся здесь.")));
      return;
    }
    let kind = "all", state = "all";
    const counts = Object.fromEntries(KINDS.map(([k]) => [k, d.tiktoks.reduce((n, t) => n + t.items.filter((x) => x.kind === k).length, 0)]));
    const chip = (label, on, click) => h("button", { class: "chip press", type: "button", "aria-pressed": String(on), onclick: click }, label);
    const list = h("div", { class: "stack" });
    const filters = h("div", { class: "stack appear" });
    function draw() {
      filters.replaceChildren(
        h("div", { class: "chips", role: "group", "aria-label": "Что показать" },
          chip(`Все (${totalItems(d)})`, kind === "all", () => { kind = "all"; draw(); }),
          ...KINDS.map(([k, t]) => chip(`${t} (${counts[k]})`, kind === k, () => { kind = k; draw(); }))),
        h("div", { class: "chips", role: "group", "aria-label": "Состояние" },
          chip("Все", state === "all", () => { state = "all"; draw(); }),
          chip("Надетые", state === "worn", () => { state = "worn"; draw(); }),
          chip("Скрытые", state === "hidden", () => { state = "hidden"; draw(); })));
      const cards = d.tiktoks.map((t) => {
        const shown = t.items.filter((x) => (kind === "all" || x.kind === kind) && (state === "all" || (state === "worn") === !!x.worn));
        const head = h("div", { class: "tt-head" }, h("div", { class: "t" }, "SkyTok · " + handleOf(t)), h("span", { class: "s" }, "TikTok"));
        const body = [];
        if (!t.items.length) body.push(h("p", { class: "note" }, "На этом аккаунте пока нет значков, рамок и шрифтов."));
        else if (!shown.length) body.push(h("p", { class: "note" }, "Ничего не подходит под фильтр."));
        else for (const [k, title] of KINDS) {
          const part = shown.filter((x) => x.kind === k);
          if (part.length) body.push(h("div", { class: "kind" }, h("h3", {}, `${title} (${part.length})`), h("div", { class: "awards" }, ...part.map((x) => itemChip(x, t)))));
        }
        return h("section", { class: "tt-card appear" }, head, ...body);
      });
      list.replaceChildren(...cards);
    }
    draw();
    panel.replaceChildren(h("section", { class: "section appear" }, h("h2", {}, "Значки, рамки и шрифты", h("small", {}, `Всего: ${totalItems(d)}`))), filters, list);
  }

  // three steps: what → check → confirm by the receiver's @handle. The server checks it all again (skyid-collection.mjs).
  function transferModal(d, done) {
    const tts = d.tiktoks;
    let from = tts[0].uid, to = tts[1].uid, picked = new Set(), agreed = false, pv = null;
    const byUid = (u) => tts.find((t) => t.uid === u);
    const progress = (n) => {   // the width through CSSOM: the page's CSP has no inline styles
      const fill = h("i", {});
      fill.style.width = `${Math.round(n * 100 / 3)}%`;
      return h("div", { class: "steps", role: "progressbar", "aria-valuemin": "1", "aria-valuemax": "3", "aria-valuenow": String(n), "aria-label": `Шаг ${n} из 3` },
        h("div", { class: "s" }, `Шаг ${n} из 3`), h("div", { class: "bar" }, fill));
    };
    const sel = (id, label, value, other, onchange) => h("div", { class: "field" }, h("label", { for: id }, label),
      h("select", { class: "input", id, onchange: (e) => onchange(e.target.value) }, ...tts.map((t) => {
        const o = h("option", { value: t.uid, disabled: t.uid === other }, `${t.nick || handleOf(t)} (${handleOf(t)})`);
        if (t.uid === value) o.selected = true;
        return o;
      })));
    const has = (t, it) => t.items.some((x) => x.key === it.key || (it.kind === "frame" && x.kind === "frame" && x.id === it.id));
    function step1() {
      const src = byUid(from), dst = byUid(to);
      const free = src.items.filter((x) => !x.lock && !has(dst, x));
      const blocked = src.items.filter((x) => x.lock || has(dst, x));
      picked = new Set([...picked].filter((k) => free.some((x) => x.key === k)));
      const count = h("span", { class: "s" });
      const next = h("button", { class: "btn filled small press", type: "button", onclick: () => step2() }, "Дальше");
      const sync = () => { count.textContent = `Выбрано ${picked.size} из ${free.length}`; next.disabled = !picked.size; };
      const boxes = KINDS.map(([k, title]) => {
        const part = free.filter((x) => x.kind === k);
        if (!part.length) return null;
        return h("fieldset", { class: "pick" }, h("legend", {}, `${title} · ${part.length}`), ...part.map((it) => {
          const cb = h("input", { type: "checkbox", id: "p-" + it.key, checked: picked.has(it.key) });
          cb.addEventListener("change", () => { cb.checked ? picked.add(it.key) : picked.delete(it.key); sync(); });
          return h("label", { class: "check", for: "p-" + it.key }, cb, preview(it), h("span", {}, it.title));
        }));
      });
      const why = blocked.length ? h("details", { class: "note" }, h("summary", {}, `Не переносятся: ${blocked.length}`),
        h("ul", {}, ...blocked.map((x) => h("li", {}, `${x.title} — ${x.lock || "у получателя это уже есть"}`)))) : null;
      const setAll = (on) => { picked = on ? new Set(free.map((x) => x.key)) : new Set(); for (const cb of modal.querySelectorAll(".pick input")) cb.checked = on; sync(); };
      openModal(h("h2", {}, "Перенос наград"), progress(1),
        sel("t-from", "Откуда", from, to, (v) => { from = v; picked = new Set(); step1(); }),
        sel("t-to", "Куда", to, from, (v) => { to = v; step1(); }),
        h("p", { class: "note" }, `Доступно для переноса: ${free.length}`),
        free.length ? h("div", { class: "row-btns" },
          h("button", { class: "btn text small press", type: "button", onclick: () => setAll(true) }, "Выбрать всё"),
          h("button", { class: "btn text small press", type: "button", onclick: () => setAll(false) }, "Снять всё"), count)
          : h("p", { class: "note" }, "С этого аккаунта переносить нечего."),
        ...boxes.filter(Boolean), why,
        h("div", { class: "actions" }, h("button", { class: "btn text small press", type: "button", onclick: closeModal }, "Отмена"), next));
      sync();
    }
    async function step2(fresh) {
      if (!fresh) {
        const r = await api("POST", "/transfer/preview", { from, to, items: [...picked] });
        if (r.status !== 200) { say(r.body.message || "Не получилось проверить."); return; }
        pv = r.body;
      } else pv = fresh;
      agreed = false;
      const next = h("button", { class: "btn filled small press", type: "button", disabled: true, onclick: () => step3() }, "Дальше");
      const cb = h("input", { type: "checkbox", id: "t-agree" });
      cb.addEventListener("change", () => { agreed = cb.checked; next.disabled = !agreed || !pv.items.length; });
      openModal(h("h2", {}, "Проверьте перенос"), progress(2),
        h("div", { class: "pair" }, h("strong", {}, handleOf(pv.from)), h("span", { class: "arrow", "aria-hidden": "true" }, "→"), h("strong", {}, handleOf(pv.to))),
        h("div", { class: "group" }, ...pv.items.map((it) => h("div", { class: "row item" }, preview(it), h("div", { class: "txt" }, h("div", { class: "t" }, it.title), h("div", { class: "s" }, KIND_ONE[it.kind]))))),
        pv.problems.length ? h("p", { class: "alert" }, `Не перенесётся: ${pv.problems.map((x) => x.why).join("; ")}`) : null,
        h("p", { class: "note" }, `Всё выбранное снимется с ${handleOf(pv.from)} и появится на ${handleOf(pv.to)}. Вернуть можно только обратным переносом.`),
        h("label", { class: "check", for: "t-agree" }, cb, h("span", {}, "Понимаю, что награды уйдут с исходного аккаунта")),
        h("div", { class: "actions" }, h("button", { class: "btn text small press", type: "button", onclick: () => step1() }, "Назад"), next));
    }
    function step3() {
      const target = pv.to;
      const want = target.handle ? target.handle.toLowerCase() : target.uid;
      const input = h("input", { class: "input", id: "t-confirm", autocapitalize: "none", spellcheck: "false", autocomplete: "off",
        placeholder: target.handle ? "@" + target.handle : target.uid });
      const err = h("p", { class: "alert", role: "alert", hidden: true });
      const go = h("button", { class: "btn filled small press", type: "button", disabled: true, onclick: async () => {
        go.disabled = true;
        const r = await api("POST", "/transfer", { from: pv.from.uid, to: pv.to.uid, items: pv.items.map((x) => x.key), rev: pv.rev, confirm: input.value });
        if (r.status === 409 && r.body.preview) { say(r.body.message); step2(r.body.preview); return; }
        if (r.status !== 200) { go.disabled = false; err.textContent = r.body.message || "Не получилось перенести."; err.hidden = false; return; }
        const c = r.body.counts;
        const got = KINDS.filter(([k]) => c[k]).map(([k, t]) => `${t.toLowerCase()}: ${c[k]}`).join(", ");
        openModal(h("div", { class: "wait" }, h("h2", {}, "Перенесено"), h("p", {}, `${handleOf(r.body.to)} получил ${got}.`),
          h("p", {}, "SkyTok покажет изменения после обновления профиля.")),
          h("div", { class: "actions" }, h("button", { class: "btn filled small press", type: "button", onclick: closeModal }, "Готово")));
        done();
      } }, "Перенести");
      input.addEventListener("input", () => { const v = input.value.trim().replace(/^@/, "").toLowerCase(); go.disabled = v !== want; });
      openModal(h("h2", {}, "Подтвердите получателя"), progress(3),
        h("p", { class: "note" }, `${pv.items.length} ${pv.items.length === 1 ? "предмет" : "предм."} с ${handleOf(pv.from)} на ${handleOf(pv.to)}: ${pv.items.map((x) => x.title).join(", ")}.`),
        h("div", { class: "field" }, h("label", { for: "t-confirm" }, target.handle ? `Введите @${target.handle}` : `Введите UID ${target.uid}`), input), err,
        h("div", { class: "actions" }, h("button", { class: "btn text small press", type: "button", onclick: () => step2(pv) }, "Назад"), go));
    }
    step1();
  }

  // ---- the consent screen: /authorize?client_id=…&redirect_uri=…&scope=…&state=… ----------------------------------------
  async function consentView(me) {
    const r = await api("GET", "/oauth/authorize" + location.search);
    if (r.status === 200 && r.body.redirect) { location.replace(r.body.redirect); return; }
    if (r.status !== 200) {
      app.replaceChildren(h("div", { class: "col" }, h("p", { class: "alert appear", role: "alert" }, r.body.message || "Ссылка для входа неправильная."),
        h("a", { class: "btn tonal press", href: "/id/" }, "Открыть SkyID")));
      return;
    }
    const v = r.body, a = me.account;
    const go = h("button", { class: "btn filled press", type: "button", onclick: async () => {
      go.disabled = true;
      const x = await api("POST", "/oauth/authorize", Object.fromEntries(new URLSearchParams(location.search)));
      if (x.status === 200 && x.body.redirect) { location.replace(x.body.redirect); return; }
      go.disabled = false; say(x.body.message || "Не получилось.");
    } }, "Разрешить и продолжить");
    app.replaceChildren(h("div", { class: "col" },
      h("section", { class: "banner appear" }, h("h1", {}, `Войти в ${v.app.name}`),
        h("p", {}, v.app.official ? "Официальный сервис Sky." : v.app.author ? `Стороннее приложение. Автор: @${v.app.author.username} · ID ${v.app.author.sky_id}` : "Стороннее приложение."),
        v.app.description ? h("p", {}, v.app.description) : null),
      h("div", { class: "card stack appear" },
        h("div", { class: "tt-head" }, avatar(a, "sm"), h("div", { class: "txt" }, h("div", { class: "t" }, a.name || a.username), h("div", { class: "s" }, `@${a.username} · ID ${a.sky_id}`))),
        h("strong", {}, `Приложение просит ${v.scopes.length} ${v.scopes.length === 1 ? "разрешение" : v.scopes.length < 5 ? "разрешения" : "разрешений"}`),
        h("div", { class: "group" }, ...v.scopes.map((x) => row(null, h("span", {}, x.title, x.sensitive ? h("span", { class: "tag" }, "Важно") : null), x.desc))),
        h("p", { class: "note" }, "После входа вы вернётесь на ", h("b", { class: "addr" }, v.redirect_uri)),
        v.already ? h("p", { class: "note" }, "Вы уже давали это разрешение. Отозвать можно в SkyID → Профиль → «Подключённые приложения».") : null,
        go, h("a", { class: "btn text press", href: "/id/" }, "Отмена, открыть SkyID"))));
  }

  // ---- link from the mod ------------------------------------------------------------------------------------------------
  function confetti() {
    if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    const box = h("div", { class: "confetti", "aria-hidden": "true" });
    const colors = ["#6F9FF4", "#B6E4FC", "#3A5F94", "#D6E3FF", "#FFB4AB", "#FFFFFF"];
    for (let i = 0; i < 80; i++) {
      const p = h("i", {});
      p.style.left = Math.random() * 100 + "vw";
      p.style.background = colors[i % colors.length];
      p.style.setProperty("--dx", (Math.random() * 200 - 100) + "px");
      p.style.setProperty("--r", (Math.random() * 720 - 360) + "deg");
      p.style.animationDelay = Math.random() * 300 + "ms";
      box.append(p);
    }
    document.body.append(box);
    setTimeout(() => box.remove(), 2200);
  }
  async function linkView(code, me) {
    const r = await api("GET", "/link/" + code);
    if (r.status !== 200) { app.replaceChildren(h("div", { class: "col" }, h("p", { class: "alert appear" }, "Заявка не найдена. Откройте её из SkyTok ещё раз."))); return; }
    const v = r.body;
    const a = me.account;
    const tt = { name: v.nick, username: v.handle, avatar: v.avatar };
    const card = h("div", { class: "card stack appear" });
    const head = h("section", { class: "banner appear" }, h("h1", {}, "Привязать TikTok к SkyID"),
      h("p", {}, "После привязки на профиле появится значок SkyID, а донаты по вашему SkyID будут видны в SkyTok."));
    const pair = h("div", { class: "pair" },
      h("div", { class: "side" }, avatar(tt), h("strong", {}, v.nick || "@" + v.handle), h("span", { class: "note" }, v.handle ? "@" + v.handle : "UID " + v.uid)),
      h("span", { class: "arrow", "aria-hidden": "true" }, "→"),
      h("div", { class: "side" }, avatar(a), h("strong", {}, a.name || a.username), h("span", { class: "note" }, `@${a.username} · ID ${a.sky_id}`)));
    if (v.state !== "pending") {
      const why = { done: "Эта заявка уже выполнена.", expired: "Заявка устарела. Откройте её из SkyTok ещё раз.", cancelled: "Заявка заменена новой.", conflict: "Этот TikTok уже привязан к другому SkyID. Сначала отвяжите его там." }[v.state] || "Заявка недоступна.";
      card.append(pair, h("p", { class: "alert" }, why), h("a", { class: "btn tonal press", href: "/id/" }, "Перейти в SkyID"));
    } else {
      const link = async () => {
        go.disabled = true;
        const c = await api("POST", "/link/" + code);
        if (c.status !== 200) { go.disabled = false; card.append(h("p", { class: "alert", role: "alert" }, c.body.message || "Не получилось привязать.")); return; }
        confetti();
        history.replaceState(null, "", "/id/");
        app.replaceChildren(h("div", { class: "col" }, h("section", { class: "banner congrats appear" },
          h("span", { class: "big-ico", "aria-hidden": "true" }, icon("idcard")),
          h("h1", {}, "Поздравляем!"),
          h("p", {}, "Вы привязали аккаунт ", h("b", {}, "@" + (c.body.handle || v.handle || v.uid)), " к SkyID ", h("b", {}, "@" + (c.body.username || a.username)), "."),
          h("span", { class: "pill static" }, "Выдан значок SkyID в профиль TikTok"),
          h("a", { class: "btn filled press", href: "/id/" }, "Перейти в SkyID"))));
      };
      const go = h("button", { class: "btn filled press", type: "button", onclick: link }, "Привязать");
      card.append(pair, h("p", { class: "note" }, "Привязать можно, только если это ваш TikTok: заявку создал SkyTok на этом аккаунте."), go,
        h("a", { class: "btn text press", href: "/id/" }, "Отмена"));
      // signed in (or made the SkyID) right from this link: it goes on by itself, like the reference's ID
      if (sessionStorage.getItem("skyid.linkflow") === code) {
        sessionStorage.removeItem("skyid.linkflow");
        app.replaceChildren(h("div", { class: "col" }, h("div", { class: "wait appear" }, h("div", { class: "spinner", "aria-hidden": "true" }), h("p", {}, "Привязываем TikTok…"))));
        await link();
        if (!app.querySelector(".congrats")) app.replaceChildren(h("div", { class: "col" }, head, card));
        return;
      }
    }
    app.replaceChildren(h("div", { class: "col" }, head, card));
  }

  // ---- router -----------------------------------------------------------------------------------------------------------
  $("#signout").addEventListener("click", async () => { await api("POST", "/logout"); loginView(); });

  async function route() {
    stopPoll();
    const params = new URLSearchParams(location.search);
    const r = await api("GET", "/me");
    const link = /^\/link\/([a-z0-9]{16})$/.exec(PATH);
    if (r.status === 401 || r.status === 0) {
      loginView(params.get("error") || (r.status === 0 ? r.body.message : link ? "Войдите в SkyID, чтобы привязать TikTok." : PATH === "/authorize" ? "Войдите в SkyID, чтобы продолжить в приложении." : null));
      return;
    }
    const me = r.body;
    $("#signout").hidden = false;
    if (params.get("added") === "google") { say("Google подключён"); history.replaceState(null, "", location.pathname); }
    if (params.get("error")) { say(params.get("error")); history.replaceState(null, "", location.pathname); }
    if (me.account.setup || !me.account.username) {
      setupView(me, () => { const back = params.get("back"); history.replaceState(null, "", back && BACK_OK.test(back) ? back : "/id/"); route(); });
      return;
    }
    if (link) { await linkView(link[1], me); return; }
    if (PATH === "/authorize") { $("#signout").hidden = false; await consentView(me); return; }
    cabinet(me);
  }
  // «#awards» opens its tab
  window.addEventListener("hashchange", () => {
    const t = ["awards"].includes(location.hash.slice(1)) ? location.hash.slice(1) : "profile";
    if (t !== TAB) { TAB = t; menu.hidden = true; route(); }
  });
  route();
})();
