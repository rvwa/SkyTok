// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// 18.12 (owner, Saved 331124): donations through YooMoney give the Supporter badge by themselves.
// Contract with the mod: side-session-notes/…/2026-12-18-donate-contract.md.
//
//   GET  /donate.json               {fundraise, stars, any, min_rub, support_rub, donate_min_rub, auto}
//   GET  /donate[?uid=]             19.12 (owner, Saved 332008/332044, then in chat): two donations on one page — Supporter
//                                   (SkyTok ID + from support_rub, the badge by itself) and «любая сумма» (a link to the
//                                   wallet's own page, no label, no badge); `any` in donate.json points here
//   POST /donate/go  (form: uid, sum, type AC|PC)  → 303 to YooMoney's form with the label of that uid's order
//   POST /donate/order  {uid}       {ok, label, pay_url, pay_page, min_rub, support_rub, donate_min_rub} | {ok:false, error}   (only while auto)
//   min_rub = support_rub = what gives Supporter (mod 2.1.156 reads min_rub as that); donate_min_rub = the form's smallest sum
//   GET  /donate/status?uid=        {status: none|pending|paid|granted|underpaid, label, updated}
//   GET  /donate/pay/<label>        a page with YooMoney's own transfer form (quickpay, POST only), the order's label in it
//   POST /donate/yoomoney           YooMoney HTTP notifications (form-urlencoded, `sign` = HMAC-SHA256)
//   GET  /donate/admin/stats        the owner's bot (local + write token): totals for today / 7 / 30 days / all
//   POST /donate/admin/manual       the owner's bot: {kind: "stars"|"withdraw"|"grant", amount?, uid?, note?}
//
// Settings live in /etc/skytok/env only: YOOMONEY_WALLET, YOOMONEY_SECRET (the notification secret), DONATE_AUTO=1,
// DONATE_MIN_RUB (the smallest donation the form takes, 50) and DONATE_SUPPORT_RUB (what gives Supporter, 200; owner 18.12:
// «мин сумму доната 50 р, но для саппорта 200»). Without the first three auto stays false and the mod shows only the
// manual way (receipt + ID to the bot).
// Status of an order: pending (nothing paid) → underpaid (paid, less than the Supporter sum: thanks, no badge) → granted
// («paid» only for the moment between a full payment and the badge being written). Top-ups on the same label add up.
// Money is kept in kopecks (integers). One order (label) gives Supporter once; a notification is taken once per
// operation_id. Test, held, foreign-currency and underpaid transfers give nothing.
import crypto from "node:crypto";
import fs from "node:fs";
import fsp from "node:fs/promises";
import path from "node:path";
import { writeBadges } from "../badges-worker/promo.js";

const FUNDRAISE = "https://yoomoney.ru/fundraise/1M8EDRAE15I.261218";
const STARS = "https://t.me/nebeesny";
const QUICKPAY = "https://yoomoney.ru/quickpay/confirm";
const ORDER_LIFE = 24 * 3600;   // a pending order of the same uid is handed out again for a day
const UID = /^\d{1,30}$/;
const LABEL = /^sd[0-9a-f]{20}$/;
export const ANON = "sd" + "0".repeat(20);   // 19.12 first version of /donate (without an ID): still counted if it comes
const now = () => Math.floor(Date.now() / 1000);

export function kopecks(s) {
  const m = /^(\d{1,9})(?:\.(\d{1,2}))?$/.exec(String(s ?? "").trim());
  return m ? Number(m[1]) * 100 + Number((m[2] || "0").padEnd(2, "0")) : null;
}
const rub = (k) => (k / 100).toFixed(2).replace(/\.00$/, "");

// RFC 3986 percent-encoding of a value, hex digits upper or lower case.
function enc3986(v, lower) {
  const s = encodeURIComponent(v).replace(/[!'()*]/g, (c) => "%" + c.charCodeAt(0).toString(16).toUpperCase());
  return lower ? s.replace(/%[0-9A-F]{2}/g, (x) => x.toLowerCase()) : s;
}
const sameHex = (a, b) => {
  const x = Buffer.from(String(a).toLowerCase()), y = Buffer.from(String(b).toLowerCase());
  return x.length === y.length && x.length > 0 && crypto.timingSafeEqual(x, y);
};
// YooMoney's notification check: `sign` = HMAC-SHA256(secret, every other parameter sorted by name, «key=value» joined
// with «&», values RFC 3986-encoded), lower-case hex. The old sha1_hash (gone since 18.05.2026) is still accepted if a
// notification carries it instead.
export function notificationValid(params, secret) {
  if (!secret) return false;
  const sign = params.get("sign");
  if (sign) {
    const keys = [...new Set(params.keys())].filter((k) => k !== "sign").sort();
    return [false, true].some((lower) => {
      const line = keys.map((k) => `${k}=${enc3986(params.get(k) ?? "", lower)}`).join("&");
      return sameHex(crypto.createHmac("sha256", secret).update(line, "utf8").digest("hex"), sign);
    });
  }
  const sha1 = params.get("sha1_hash");
  if (!sha1) return false;
  const f = (k) => params.get(k) ?? "";
  const line = [f("notification_type"), f("operation_id"), f("amount"), f("currency"), f("datetime"), f("sender"),
    f("codepro"), secret, f("label")].join("&");
  return sameHex(crypto.createHash("sha1").update(line, "utf8").digest("hex"), sha1);
}

/**
 * 20.12 SkyID (part 7): `sky` = {skyOf(uid), grant(sky, right, key, rec), revoke(sky, right, key, rec)} from skyid.mjs.
 * An order with `sky` gives the right to that SkyID only (recipient_sky_id); an old order by a TikTok UID that is linked
 * to a SkyID is made out to that SkyID too. Without `sky` everything works the old way, by UID.
 */
export function createDonate({ dir, env = process.env, origin = "https://skytok.site", BADGES, event = () => {}, sky = null }) {
  fs.mkdirSync(path.join(dir, "orders"), { recursive: true, mode: 0o700 });
  fs.mkdirSync(path.join(dir, "ops"), { recursive: true, mode: 0o700 });
  const LEDGER = path.join(dir, "ledger.jsonl");
  const UIDS = path.join(dir, "uids.json");
  const SKYS = path.join(dir, "skys.json");   // sky -> {labels: [...newest last], day, n}: «Мои донаты», the daily cap

  const cfg = () => {
    const wallet = String(env.YOOMONEY_WALLET || "").trim();
    const secret = String(env.YOOMONEY_SECRET || "");
    const min = Math.max(1, Math.min(100000, Number.parseInt(env.DONATE_MIN_RUB || "50", 10) || 50));
    const support = Math.max(min, Math.min(100000, Number.parseInt(env.DONATE_SUPPORT_RUB || "200", 10) || 200));
    return { wallet, secret, min, support, auto: env.DONATE_AUTO === "1" && /^\d{11,20}$/.test(wallet) && secret.length >= 8 };
  };

  // Everything that changes the files goes one at a time.
  let chain = Promise.resolve();
  const serial = (fn) => { const r = chain.then(fn, fn); chain = r.catch(() => {}); return r; };

  const readJSON = async (f, fallback) => { try { return JSON.parse(await fsp.readFile(f, "utf8")); } catch { return fallback; } };
  async function writeJSON(f, obj) {
    const tmp = `${f}.tmp-${crypto.randomUUID()}`;
    await fsp.writeFile(tmp, JSON.stringify(obj), { mode: 0o600, flag: "wx" });
    await fsp.rename(tmp, f);
  }
  const orderFile = (label) => path.join(dir, "orders", label + ".json");
  const getOrder = (label) => (LABEL.test(label) ? readJSON(orderFile(label), null) : Promise.resolve(null));
  const putOrder = (o) => writeJSON(orderFile(o.label), o);
  const ledger = (rec) => fsp.appendFile(LEDGER, JSON.stringify({ t: now(), ...rec }) + "\n", { mode: 0o600 });

  function publicConfig() {
    const c = cfg();
    return { fundraise: env.DONATE_FUNDRAISE || FUNDRAISE, stars: env.DONATE_STARS || STARS,
      ...(c.auto ? { any: `${origin}/donate` } : {}), min_rub: c.support, support_rub: c.support, donate_min_rub: c.min, auto: c.auto };
  }

  // pay_url goes straight to YooMoney (mod 2.1.156 opens only https://yoomoney.ru…): the quickpay form as a GET link,
  // checked 18.12 — it opens «Перевод по кнопке» with the sum. pay_page is ours, with a sum field from donate_min_rub.
  const quick = (c, label, sum = c.support, type = "AC") => `${QUICKPAY}?` + new URLSearchParams({ receiver: c.wallet,
    "quickpay-form": "button", paymentType: type, sum: String(sum), label, successURL: `${origin}/donate/done` }).toString();
  // Remembers an order under the SkyIDs it concerns (recipient, payer). Inside serial().
  async function remember(label, ...ids) {
    const skys = await readJSON(SKYS, {});
    for (const id of new Set(ids.filter(Boolean))) {
      const e = skys[id] || { labels: [] };
      e.labels = [...e.labels.filter((x) => x !== label), label].slice(-100);
      skys[id] = e;
    }
    await writeJSON(SKYS, skys);
  }
  const skyOf = async (uid) => (sky ? await sky.skyOf(uid).catch(() => null) : null) || null;

  // The open order of a uid (handed out again for a day), or a new one: {label} | {error, status}. Inside serial().
  async function labelFor(c, uid) {
    const uids = await readJSON(UIDS, {});
    const last = uids[uid] && await getOrder(uids[uid].label);
    const t = now();
    const to = await skyOf(uid);   // 20.12: a linked UID pays for its SkyID
    if (last && last.status === "pending" && t - last.at < ORDER_LIFE && last.min_k === c.min * 100 && last.support_k === c.support * 100 && (last.sky || null) === to)
      return { label: last.label };
    const day = (uids[uid]?.day === Math.floor(t / 86400) ? uids[uid].n : 0) || 0;
    if (day >= 10) return { status: 429, error: "too_many_orders" };
    const label = "sd" + crypto.randomBytes(10).toString("hex");
    const o = { label, uid, at: t, updated: t, status: "pending", min_k: c.min * 100, support_k: c.support * 100, paid_k: 0, credited_k: 0, ops: [],
      ...(to ? { sky: to, item: "supporter", item_v: 1, payer_sky: to, payer_uid: uid } : {}) };
    await putOrder(o);
    if (to) await remember(label, to);
    uids[uid] = { label, day: Math.floor(t / 86400), n: day + 1 };
    await writeJSON(UIDS, uids);
    return { label };
  }

  const order = (uid) => serial(async () => {
    const c = cfg();
    if (!c.auto) return { status: 409, body: { ok: false, error: "auto_off" } };
    if (typeof uid !== "string" || !UID.test(uid)) return { status: 400, body: { ok: false, error: "bad_uid" } };
    const r = await labelFor(c, uid);
    if (r.error) return { status: r.status, body: { ok: false, error: r.error } };
    return { status: 200, body: { ok: true, label: r.label, pay_url: quick(c, r.label), pay_page: `${origin}/donate/pay/${r.label}`,
      min_rub: c.support, support_rub: c.support, donate_min_rub: c.min } };
  });

  // POST /donate/go from the /donate page: {redirect} to YooMoney, or {status, page} with the reason shown on the page.
  const go = (params, lang = "ru") => serial(async () => {
    const c = cfg();
    const uid = String(params.get("uid") || "").replace(/\s+/g, "");
    // the page's chips send `sum`, its «другая сумма» field `other` (it wins when filled)
    const sumText = String(params.get("other") || "").trim().replace(",", ".") || String(params.get("sum") || "").trim().replace(",", ".");
    // the way to pay is chosen on YooMoney's page; an old cached form may still send «PC»
    const type = params.get("type") === "PC" ? "PC" : "AC";
    const again = (why) => ({ status: 400, page: anyPage({ uid, sum: sumText, why, lang }) });
    if (!c.auto) return { status: 409, page: anyPage({ why: tr(lang, "off"), lang }) };
    if (!/^\d{5,30}$/.test(uid)) return again(tr(lang, "bad_id"));
    const k = kopecks(sumText);
    if (!k || k < c.support * 100 || k > 100000 * 100) return again(tr(lang, "bad_sum", { n: c.support }));
    const r = await labelFor(c, uid);
    if (r.error) return again(tr(lang, "busy"));
    return { redirect: quick(c, r.label, rub(k), type) };
  });

  async function status(uid) {
    if (typeof uid !== "string" || !UID.test(uid)) return { status: 400, body: { error: "bad_uid" } };
    const uids = await readJSON(UIDS, {});
    const o = uids[uid] && await getOrder(uids[uid].label);
    if (!o) return { status: 200, body: { status: "none" } };
    return { status: 200, body: { status: o.status, label: o.label, updated: o.updated, paid_rub: o.paid_k / 100 } };
  }

  // 22.12 (owner, Saved 335708): one «Пожертвовать» button instead of «Картой» / «ЮMoney» (both opened the same YooMoney
  // page, where the way to pay is chosen anyway), and the page in the site's languages (Accept-Language or ?lang=)
  const L = {
    ru: { title: "Поддержать SkyTok", thanks: "Спасибо, что помогаешь моду развиваться.", sup_sub: "Значок в профиле и бета-тест. Выдаётся сам.",
      id: "Твой SkyTok ID", id_ph: "Например, 7555802330240336918", id_link: "Вписан из SkyTok, проверь.", id_help: "В SkyTok: раздел «Пожертвования», там его можно скопировать.",
      sum: "Сумма", other: "Другая сумма, от %n ₽", other_l: "Другая сумма, ₽", donate: "Пожертвовать",
      note: "Оплата на стороне ЮMoney. Значок придёт за минуту-другую после оплаты, комиссия ему не мешает.",
      any: "Любая сумма", any_sub: "Просто поддержать, без значка.", any_btn: "Пожертвовать любую сумму", q: "Вопросы по донатам —",
      off: "Приём донатов сейчас выключен.", bad_id: "Впиши SkyTok ID — только цифры, он в SkyTok в разделе «Пожертвования».",
      bad_sum: "Для значка — от %n до 100 000 ₽.", busy: "Слишком много попыток с этим ID за сегодня. Попробуй завтра.",
      pay_lead: "Донат через ЮMoney от %m ₽. От %n ₽ — значок Supporter: он придёт сам, когда ЮMoney подтвердит перевод.", pay_sum: "Сумма, ₽ (от %m)",
      done: "Спасибо!", done_p: "Вернись в SkyTok: значок Supporter появится, когда ЮMoney подтвердит перевод, обычно за минуту." },
    uk: { title: "Підтримати SkyTok", thanks: "Дякуємо, що допомагаєш моду розвиватися.", sup_sub: "Значок у профілі та бета-тест. Видається сам.",
      id: "Твій SkyTok ID", id_ph: "Наприклад, 7555802330240336918", id_link: "Вписано зі SkyTok, перевір.", id_help: "У SkyTok: розділ «Пожертви», там його можна скопіювати.",
      sum: "Сума", other: "Інша сума, від %n ₽", other_l: "Інша сума, ₽", donate: "Пожертвувати",
      note: "Оплата на боці ЮMoney. Значок прийде за хвилину-дві після оплати, комісія йому не заважає.",
      any: "Будь-яка сума", any_sub: "Просто підтримати, без значка.", any_btn: "Пожертвувати будь-яку суму", q: "Питання щодо донатів —",
      off: "Приймання донатів зараз вимкнено.", bad_id: "Впиши SkyTok ID — лише цифри, він у SkyTok у розділі «Пожертви».",
      bad_sum: "Для значка — від %n до 100 000 ₽.", busy: "Забагато спроб із цим ID за сьогодні. Спробуй завтра.",
      pay_lead: "Донат через ЮMoney від %m ₽. Від %n ₽ — значок Supporter: він прийде сам, коли ЮMoney підтвердить переказ.", pay_sum: "Сума, ₽ (від %m)",
      done: "Дякуємо!", done_p: "Повернись у SkyTok: значок Supporter з’явиться, коли ЮMoney підтвердить переказ, зазвичай за хвилину." },
    be: { title: "Падтрымаць SkyTok", thanks: "Дзякуй, што дапамагаеш моду развівацца.", sup_sub: "Значок у профілі і бэта-тэст. Выдаецца сам.",
      id: "Твой SkyTok ID", id_ph: "Напрыклад, 7555802330240336918", id_link: "Упісаны са SkyTok, правер.", id_help: "У SkyTok: раздзел «Ахвяраванні», там яго можна скапіяваць.",
      sum: "Сума", other: "Іншая сума, ад %n ₽", other_l: "Іншая сума, ₽", donate: "Ахвяраваць",
      note: "Аплата на баку ЮMoney. Значок прыйдзе за хвіліну-другую пасля аплаты, камісія яму не замінае.",
      any: "Любая сума", any_sub: "Проста падтрымаць, без значка.", any_btn: "Ахвяраваць любую суму", q: "Пытанні пра донаты —",
      off: "Прыём донатаў зараз выключаны.", bad_id: "Упішы SkyTok ID — толькі лічбы, ён у SkyTok у раздзеле «Ахвяраванні».",
      bad_sum: "Для значка — ад %n да 100 000 ₽.", busy: "Занадта шмат спроб з гэтым ID за сёння. Паспрабуй заўтра.",
      pay_lead: "Донат праз ЮMoney ад %m ₽. Ад %n ₽ — значок Supporter: ён прыйдзе сам, калі ЮMoney пацвердзіць перавод.", pay_sum: "Сума, ₽ (ад %m)",
      done: "Дзякуй!", done_p: "Вярніся ў SkyTok: значок Supporter з’явіцца, калі ЮMoney пацвердзіць перавод, звычайна за хвіліну." },
    en: { title: "Support SkyTok", thanks: "Thank you for helping the mod grow.", sup_sub: "A profile badge and the beta. Given automatically.",
      id: "Your SkyTok ID", id_ph: "For example, 7555802330240336918", id_link: "Filled in from SkyTok, check it.", id_help: "In SkyTok: the «Donations» section, you can copy it there.",
      sum: "Amount", other: "Other amount, from %n ₽", other_l: "Other amount, ₽", donate: "Donate",
      note: "Payment is made on YooMoney. The badge arrives a minute or two after payment; the fee does not affect it.",
      any: "Any amount", any_sub: "Just support, no badge.", any_btn: "Donate any amount", q: "Questions about donations —",
      off: "Donations are turned off right now.", bad_id: "Enter your SkyTok ID — digits only, it is in SkyTok in the «Donations» section.",
      bad_sum: "For the badge — from %n to 100,000 ₽.", busy: "Too many attempts with this ID today. Try again tomorrow.",
      pay_lead: "Donate via YooMoney from %m ₽. From %n ₽ you get the Supporter badge: it arrives by itself once YooMoney confirms the payment.", pay_sum: "Amount, ₽ (from %m)",
      done: "Thank you!", done_p: "Go back to SkyTok: the Supporter badge appears once YooMoney confirms the payment, usually within a minute." },
  };
  /** The page's language: ?lang= if it is one of ours, else the first of Accept-Language we have, else Russian. */
  function langOf(query, acceptLanguage) {
    const q = String(query || "").toLowerCase();
    if (L[q]) return q;
    for (const part of String(acceptLanguage || "").split(",")) { const l = part.trim().slice(0, 2).toLowerCase(); if (L[l]) return l; }
    return "ru";
  }
  const tr = (lang, k, vars = {}) => String((L[lang] || L.ru)[k] ?? L.ru[k]).replace(/%([a-z])/g, (_, v) => String(vars[v] ?? ""));
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
  async function payPage(label, lang = "ru") {
    const c = cfg();
    const o = c.auto ? await getOrder(label) : null;
    if (!o) return null;
    const min = Math.ceil(o.min_k / 100), support = Math.ceil(supportK(o) / 100);
    const form = (type, text, cls) => `<form method="POST" action="${QUICKPAY}">` +
      `<input type="hidden" name="receiver" value="${esc(c.wallet)}"><input type="hidden" name="quickpay-form" value="button">` +
      `<input type="hidden" name="paymentType" value="${type}"><input type="hidden" name="label" value="${esc(o.label)}">` +
      `<input type="hidden" name="successURL" value="${esc(origin)}/donate/done">` +
      `<label>${esc(tr(lang, "pay_sum", { m: min }))}<input name="sum" type="number" inputmode="decimal" min="${min}" step="1" value="${support}" required></label>` +
      `<button class="${cls}" type="submit">${text}</button></form>`;
    return `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">` +
      `<title>${esc(tr(lang, "title"))}</title><link rel="stylesheet" href="/site/style.css"></head><body><main><section class="hero">` +
      `<img class="logo" src="/site/logo.png" width="96" height="96" alt=""><h1>${esc(tr(lang, "title"))}</h1>` +
      `<p>${esc(tr(lang, "pay_lead", { m: min, n: support }))}</p>` +
      form("AC", esc(tr(lang, "donate")), "primary") +
      `</section></main></body></html>`;
  }
  // The channel's and the mod's link: Supporter with the badge by itself, and any sum straight to the wallet.
  const PRESETS = [200, 300, 500, 1000];
  function anyPage({ uid = "", sum = "", why = "", fromLink = false, lang = "ru" } = {}) {
    const t = (k, v) => esc(tr(lang, k, v));
    const c = cfg();
    const id = /^\d{1,30}$/.test(String(uid).replace(/\s+/g, "")) ? String(uid).replace(/\s+/g, "") : "";
    const presets = [...new Set([c.support, ...PRESETS.filter((n) => n > c.support)])].slice(0, 4);
    const want = Number(String(sum).replace(",", ".")) || c.support;
    const chip = presets.includes(want) ? want : null;
    const radio = (name, value, text, on) => `<label class="choice"><input type="radio" name="${name}" value="${esc(value)}"${on ? " checked" : ""}><span>${text}</span></label>`;
    const support = !c.auto ? "" : `<section class="pay-card" aria-labelledby="sup">` +
      `<header><img src="/site/logo.png" width="44" height="44" alt=""><div><h2 id="sup">Supporter</h2>` +
      `<p class="sub">${t("sup_sub")}</p></div></header>` +
      (why ? `<p class="alert" role="alert">${esc(why)}</p>` : "") +
      `<form method="POST" action="/donate/go">` +
      `<label class="field"><span class="name">${t("id")}</span>` +
      `<input class="input" name="uid" inputmode="numeric" autocomplete="off" pattern="[0-9 ]{5,40}" maxlength="40" value="${esc(id)}" placeholder="${t("id_ph")}" required>` +
      `<span class="help">${id && fromLink ? t("id_link") : t("id_help")}</span></label>` +
      `<fieldset class="field"><legend>${t("sum")}</legend><div class="choices">` +
      presets.map((n) => radio("sum", n, `${n} ₽`, n === chip)).join("") + `</div>` +
      `<input class="input other" name="other" type="number" inputmode="numeric" min="${c.support}" max="100000" step="1" value="${chip ? "" : esc(String(want))}" placeholder="${t("other", { n: c.support })}" aria-label="${t("other_l")}">` +
      `</fieldset>` +
      `<input type="hidden" name="lang" value="${lang}">` +
      `<button class="primary go" type="submit">${t("donate")}</button>` +
      `<p class="note">${t("note")}</p>` +
      `</form></section>`;
    const any = /^\d{11,20}$/.test(c.wallet) ? `<section class="pay-card" aria-labelledby="any">` +
      `<header><div><h2 id="any">${t("any")}</h2><p class="sub">${t("any_sub")}</p></div></header>` +
      `<a class="secondary" href="https://yoomoney.ru/to/${esc(c.wallet)}" rel="noopener">${t("any_btn")}</a></section>` : "";
    return `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">` +
      `<title>${t("title")}</title><meta name="theme-color" content="#080E18"><link rel="icon" href="/site/logo.png">` +
      `<link rel="stylesheet" href="/site/style.css"><link rel="stylesheet" href="/site/donate.css"></head><body>` +
      `<header class="top"><a class="brand" href="/"><img src="/site/logo.png" width="32" height="32" alt=""> SkyTok</a></header>` +
      `<main class="donate"><section class="hero"><h1>${t("title")}</h1>` +
      `<p class="lead">${t("thanks")}</p></section>` +
      support + any + `</main>` +
      `<footer class="foot">${t("q")} <a href="https://t.me/nebeesny" rel="noopener">@nebeesny</a></footer></body></html>`;
  }
  const donePage = (lang = "ru") => `<!doctype html><html lang="${lang}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">` +
    `<title>SkyTok</title><link rel="stylesheet" href="/site/style.css"></head><body><main><section class="hero">` +
    `<img class="logo" src="/site/logo.png" width="96" height="96" alt=""><h1>${esc(tr(lang, "done"))}</h1>` +
    `<p>${esc(tr(lang, "done_p"))}</p></section></main></body></html>`;

  // The Supporter badge, the way a promo code gives it: recorded as the owner's grant, the source in grantlog.
  async function grant(o) {
    const doc = JSON.parse((await BADGES.get("badges")) || "{}");
    const log = JSON.parse((await BADGES.get("grantlog")) || "{}");
    const owner = String(doc._owner || "");
    const ownerName = (doc[owner] && doc[owner].name) || "nebeesny";
    const e = doc[o.uid] && typeof doc[o.uid] === "object" ? doc[o.uid] : {};
    e.badges = Array.isArray(e.badges) ? e.badges : [];
    e.grants = e.grants && typeof e.grants === "object" ? e.grants : {};
    const had = e.badges.includes("supporter");
    if (!had) {
      const t = now();
      e.badges.push("supporter");
      e.grants.supporter = { by: owner, byName: ownerName, at: t };
      doc[o.uid] = e;
      (log[o.uid] ||= {}).supporter = { src: "donate:" + o.label, at: t };
      await writeBadges({ BADGES }, doc);
      await BADGES.put("grantlog", JSON.stringify(log));
    }
    return had;
  }
  // Orders made before 18.12 evening carry only min_k (it was the Supporter sum then).
  const supportK = (o) => o.support_k ?? o.min_k;
  async function settle(o) {
    if (o.status === "granted" || o.status === "refunded" || o.paid_k < supportK(o)) return;
    try {
      let had;
      if (o.sky) {
        if (!sky) return;
        const r = await sky.grant(o.sky, o.item || "supporter", "order:" + o.label, { src: "yoomoney", ops: o.ops });
        if (r.status !== 200) throw new Error(`skyid grant ${r.status} ${r.body?.error || ""}`);
        had = !!r.body.already;
      } else had = await grant(o);
      o.status = "granted"; o.updated = now(); o.had = had;
      await putOrder(o);
      await ledger({ kind: "grant", src: "yoomoney", label: o.label, uid: o.uid, sky: o.sky, had });
      event("donate", "donate:" + o.label, `💖 Supporter за донат ЮMoney: ${o.sky ? "SkyID " + o.sky : o.uid}${had ? " (уже был)" : ""}, ${rub(o.paid_k)} ₽`);
    } catch (err) {
      console.error("donate grant:", err.message);
      if (!o.failed) { o.failed = now(); await putOrder(o).catch(() => {}); event("donate", "donate:fail:" + o.label, `⚠️ Донат ${o.label} оплачен, но выдать не вышло: ${err.message}. Повторю сам.`); }
    }
  }

  // One notification. Answers 200 for everything with a valid signature (YooMoney retries anything else three times).
  const notify = (params) => serial(async () => {
    const c = cfg();
    if (!c.secret) return 503;
    if (!notificationValid(params, c.secret)) return 403;
    const op = String(params.get("operation_id") || "");
    const label = String(params.get("label") || "");
    if (params.get("test_notification") === "true") {
      event("donate", "donate:test", "🧪 ЮMoney: тестовое уведомление дошло, подпись верна");
      return 200;
    }
    if (!/^[A-Za-z0-9._-]{1,64}$/.test(op)) return 400;
    const opFile = path.join(dir, "ops", op + ".json");
    if (fs.existsSync(opFile)) return 200;
    const paid = kopecks(params.get("withdraw_amount")), credited = kopecks(params.get("amount"));
    const rec = { kind: "yoomoney", op, label: label.slice(0, 64), type: String(params.get("notification_type") || "").slice(0, 20),
      paid_k: paid ?? 0, credited_k: credited ?? 0, at: String(params.get("datetime") || "").slice(0, 40) };
    const anon = label === ANON;
    const o = LABEL.test(label) && !anon ? await getOrder(label) : null;
    let why = "";
    if (params.get("currency") !== "643") why = "foreign";
    else if (paid === null || credited === null) why = "bad_amount";
    else if (params.get("unaccepted") === "true" || params.get("codepro") === "true") why = "held";
    else if (anon) why = "anon";
    else if (!o) why = "unmatched";
    if (o) { rec.uid = o.uid; if (o.sky) rec.sky = o.sky; }
    if (why) {
      await ledger({ ...rec, state: why });
      await writeJSON(opFile, { label, at: now(), state: why });
      event("donate", "donate:" + op, `💸 ЮMoney ${rub(rec.paid_k)} ₽ (зачислено ${rub(rec.credited_k)} ₽): ${
        { foreign: "не в рублях", bad_amount: "сумма не читается", held: "перевод ещё не принят", anon: "без SkyTok ID, значок не выдан",
        unmatched: label ? `метка ${label} не наша` : "без метки («любая сумма», сбор или старая ссылка): значок, если надо, — вручную" }[why]}`);
      return 200;
    }
    o.paid_k += paid; o.credited_k += credited; o.ops.push(op); o.updated = now();
    const closed = o.status === "granted" || o.status === "refunded";   // a refunded order is not given again by a later payment
    const forBadge = !closed && o.paid_k >= supportK(o);
    if (!closed) o.status = forBadge ? "paid" : "underpaid";
    await putOrder(o);
    await ledger({ ...rec, state: o.status });
    await writeJSON(opFile, { label, at: now(), state: o.status });
    const who = o.sky ? `SkyID ${o.sky}` : o.uid;
    if (o.status === "granted" && !forBadge)
      event("donate", "donate:" + op, `💖 Донат ЮMoney ${rub(paid)} ₽ для ${who} (зачислено ${rub(credited)} ₽), значок уже выдан`);
    if (o.status === "underpaid")
      event("donate", "donate:" + op, `💸 Донат ЮMoney ${rub(paid)} ₽ для ${who} (зачислено ${rub(credited)} ₽), всего ${rub(o.paid_k)} ₽ из ${rub(supportK(o))} ₽ до значка`);
    if (forBadge) await settle(o);
    return 200;
  });

  // A grant that failed (badges.json busy, disk) is tried again.
  const sweep = () => serial(async () => {
    for (const f of await fsp.readdir(path.join(dir, "orders")).catch(() => [])) {
      if (!f.endsWith(".json")) continue;
      const o = await getOrder(f.slice(0, -5));
      if (o?.status === "paid" && o.paid_k >= supportK(o)) await settle(o);
    }
  });

  // ---- SkyID (part 7) -------------------------------------------------------------------------------------------------
  const ITEMS = { supporter: { title: "Supporter", term_days: null, v: 1 } };
  function catalog() {
    const c = cfg();
    return { items: c.auto ? [{ id: "supporter", title: ITEMS.supporter.title, price_rub: c.support, term_days: null, min_rub: c.support }] : [],
      any_url: /^\d{11,20}$/.test(c.wallet) ? `https://yoomoney.ru/to/${c.wallet}` : null, auto: c.auto };
  }
  // recipient: {sky_id, username, name, avatar} (the caller checked the account is active); payer: {uid?, sky?}
  const skyOrder = ({ recipient, item, sumRub, payer = {} }) => serial(async () => {
    const c = cfg();
    if (!c.auto) return { status: 409, body: { error: "auto_off" } };
    if (!ITEMS[item]) return { status: 400, body: { error: "bad_item" } };
    const k = sumRub === undefined || sumRub === null || sumRub === "" ? c.support * 100 : kopecks(String(sumRub));
    if (!k || k < c.support * 100 || k > 100000 * 100) return { status: 400, body: { error: "bad_sum", min_rub: c.support } };
    const t = now();
    const skys = await readJSON(SKYS, {});
    const mine = skys[recipient.sky_id] || { labels: [] };
    // the same open order again (the mod reopened the card), unless something in it changed
    for (const l of [...mine.labels].reverse().slice(0, 10)) {
      const o = await getOrder(l);
      if (o && o.status === "pending" && t - o.at < ORDER_LIFE && o.sky === recipient.sky_id && o.item === item && o.sum_k === k &&
          (o.payer_uid || null) === (payer.uid || null) && (o.payer_sky || null) === (payer.sky || null) && o.support_k === c.support * 100)
        return { status: 200, body: orderBody(c, o, recipient) };
    }
    const day = Math.floor(t / 86400);
    const n = mine.day === day ? mine.n || 0 : 0;
    if (n >= 30) return { status: 429, body: { error: "too_many_orders" } };
    const label = "sd" + crypto.randomBytes(10).toString("hex");
    const o = { label, sky: recipient.sky_id, item, item_v: ITEMS[item].v, sum_k: k, payer_uid: payer.uid || undefined, payer_sky: payer.sky || undefined,
      at: t, updated: t, status: "pending", min_k: c.min * 100, support_k: c.support * 100, paid_k: 0, credited_k: 0, ops: [] };
    await putOrder(o);
    await remember(label, recipient.sky_id, payer.sky);
    const after = await readJSON(SKYS, {});
    after[recipient.sky_id] = { ...after[recipient.sky_id], day, n: n + 1 };
    await writeJSON(SKYS, after);
    return { status: 200, body: orderBody(c, o, recipient) };
  });
  const orderBody = (c, o, recipient) => ({ order: o.label, pay_url: quick(c, o.label, rub(o.sum_k)), recipient,
    item: { id: o.item, title: ITEMS[o.item].title, term_days: ITEMS[o.item].term_days }, amount_rub: Number(rub(o.sum_k)), currency: "RUB",
    expires_at: new Date((o.at + ORDER_LIFE) * 1000).toISOString() });
  // the statuses of the contract: awaiting_payment, processing, granted, cancelled, failed, refunded
  function stateOf(o) {
    if (o.status === "granted" || o.status === "refunded" || o.status === "cancelled") return o.status;
    if (o.status === "paid") return o.failed && now() - o.failed > 3600 ? "failed" : "processing";
    if (o.status === "underpaid") return "awaiting_payment";
    return now() - o.at > ORDER_LIFE ? "cancelled" : "awaiting_payment";
  }
  const view = (o, me, names = {}) => ({ order: o.label, item: o.item || "supporter", title: ITEMS[o.item || "supporter"].title,
    amount_rub: Number(rub(o.paid_k || o.sum_k || o.support_k)), currency: "RUB", status: stateOf(o),
    created: new Date(o.at * 1000).toISOString(), updated: new Date((o.updated || o.at) * 1000).toISOString(),
    recipient: { sky_id: o.sky, username: names[o.sky] ?? null }, mine: !!me && o.payer_sky === me && o.sky !== me });
  async function orderState(label, names) {
    const o = await getOrder(label);
    if (!o || !o.sky) return { status: 404, body: { error: "not_found" } };
    return { status: 200, body: view(o, null, names) };
  }
  // «Мои донаты»: orders for this SkyID and the ones it paid for others, newest first (unpaid expired ones left out)
  async function ordersOf(id) {
    const e = (await readJSON(SKYS, {}))[id];
    const out = [];
    for (const l of [...(e?.labels || [])].reverse()) {
      const o = await getOrder(l);
      if (!o || !o.sky) continue;
      if (stateOf(o) === "cancelled" && !o.paid_k && o.status !== "cancelled") continue;
      out.push(o);
    }
    return out;
  }

  async function stats() {
    let lines = [];
    try { lines = (await fsp.readFile(LEDGER, "utf8")).split("\n").filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean); } catch {}
    const msk = new Date(Date.now() + 3 * 3600_000);
    const today = Math.floor((Date.UTC(msk.getUTCFullYear(), msk.getUTCMonth(), msk.getUTCDate()) - 3 * 3600_000) / 1000);
    const t = now();
    const since = { today, week: t - 7 * 86400, month: t - 30 * 86400, all: 0 };
    const out = {};
    let credited = 0, withdrawn = 0;
    for (const r of lines) {
      if (r.kind === "yoomoney" && ["paid", "granted", "underpaid", "unmatched", "anon"].includes(r.state)) credited += r.credited_k || 0;
      if (r.kind === "withdraw") withdrawn += r.amount_k || 0;
    }
    for (const [k, from] of Object.entries(since)) {
      const s = { payments: 0, paid_k: 0, credited_k: 0, supporters: 0, review: 0, stars: 0 };
      for (const r of lines) {
        if (r.t < from) continue;
        if (r.kind === "yoomoney") {
          if (["paid", "granted", "underpaid", "unmatched", "anon"].includes(r.state)) { s.payments++; s.paid_k += r.paid_k || 0; s.credited_k += r.credited_k || 0; }
          if (["unmatched", "held", "bad_amount", "foreign"].includes(r.state)) s.review++;
        } else if (r.kind === "grant" && !r.had) s.supporters++;
        else if (r.kind === "stars") s.stars += r.amount || 0;
      }
      out[k] = s;
    }
    return { ...out, credited_k: credited, withdrawn_k: withdrawn, to_withdraw_k: Math.max(0, credited - withdrawn), config: publicConfig() };
  }

  const manual = (b) => serial(async () => {
    const kind = String(b?.kind || "");
    if (kind === "stars") {
      const n = Number(b.amount);
      if (!Number.isInteger(n) || n <= 0 || n > 1e7) return { status: 400, body: { error: "bad_amount" } };
      await ledger({ kind, amount: n, uid: UID.test(String(b.uid || "")) ? String(b.uid) : undefined, note: String(b.note || "").slice(0, 200) || undefined });
    } else if (kind === "withdraw") {
      const k = kopecks(String(b.amount ?? ""));
      if (!k) return { status: 400, body: { error: "bad_amount" } };
      await ledger({ kind, amount_k: k, note: String(b.note || "").slice(0, 200) || undefined });
    } else if ((kind === "grant" || kind === "revoke") && b.sky_id !== undefined) {
      // 20.12 SkyID: a right given or taken by hand — who did it (operator, role), why, and the payment it is about
      const id = String(b.sky_id), op = String(b.op || "");
      const reason = String(b.reason || "").trim().slice(0, 200), operator = String(b.operator || "").trim().slice(0, 60);
      if (!sky || !/^\d{6,12}$/.test(id)) return { status: 400, body: { error: "bad_sky_id" } };
      if (!/^[A-Za-z0-9._:-]{1,64}$/.test(op) || !reason || !operator) return { status: 400, body: { error: "need_op_reason_operator" } };
      const role = ["owner", "support", "developer"].includes(b.role) ? b.role : "owner";
      const rec = { src: "manual", reason, operator, role, op };
      const r = kind === "grant" ? await sky.grant(id, "supporter", "manual:" + op, rec) : await sky.revoke(id, "supporter", "manual:" + op, rec);
      if (r.status !== 200) return r;
      await ledger({ kind: kind === "grant" ? "grant" : "revoke", ...rec, sky: id, had: !!r.body.already });
      return { status: 200, body: r.body };
    } else if (kind === "refund") {
      // a payment returned: a reverse record, the right loses this order (and goes, if nothing else holds it)
      const o = await getOrder(String(b.label || ""));
      const reason = String(b.reason || "").trim().slice(0, 200), operator = String(b.operator || "").trim().slice(0, 60);
      if (!o) return { status: 404, body: { error: "not_found" } };
      if (!reason || !operator) return { status: 400, body: { error: "need_reason_operator" } };
      if (o.status === "refunded") return { status: 200, body: { ok: true, already: true } };
      const was = o.status;
      o.status = "refunded"; o.updated = now(); o.refund = { reason, operator, at: now() };
      await putOrder(o);
      await ledger({ kind: "refund", label: o.label, sky: o.sky, uid: o.uid, paid_k: o.paid_k, credited_k: -o.credited_k, reason, operator });
      if (was === "granted" && o.sky && sky) await sky.revoke(o.sky, o.item || "supporter", "order:" + o.label, { src: "refund", reason, operator });
      return { status: 200, body: { ok: true } };
    } else if (kind === "grant") {   // a Supporter the owner gave by a receipt (the bot's button)
      if (!UID.test(String(b.uid || ""))) return { status: 400, body: { error: "bad_uid" } };
      await ledger({ kind: "grant", src: "manual", uid: String(b.uid), note: String(b.note || "").slice(0, 200) || undefined });
    } else return { status: 400, body: { error: "bad_kind" } };
    return { status: 200, body: { ok: true } };
  });

  return { publicConfig, order, go, status, payPage, anyPage, donePage, langOf, notify, sweep, stats, manual,
    catalog, skyOrder, orderState, ordersOf, view };
}
