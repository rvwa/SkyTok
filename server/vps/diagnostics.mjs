// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Keep only known diagnostic fields; free text gets another privacy filter before persistence or forwarding.
import { isIP } from "node:net";
const MESSAGE = 32_000;
const REDACT_FIELD = /\b(?:authorization|proxy-authorization|set-cookie|cookie|password|passwd|secret|access[_ -]?token|refresh[_ -]?token|api[_ -]?key|x-skytok-[a-z-]+)\b(?:["']?\s*[:=]\s*).*/giu;
const URL = /\b[a-z][a-z0-9+.-]*:\/\/[^\s"'<>]+/giu;
const CREDENTIAL = /\b(?:Bearer\s+[^,\s]+|gh[pousr]_[A-Za-z0-9]{28,}|github_pat_[A-Za-z0-9_]{35,}|sk_live_[A-Za-z0-9]{20,}|[0-9]{7,15}:[A-Za-z0-9_-]{33,45}|[A-Fa-f0-9]{40,})\b/gu;
const PRIVATE_KEY = /-----BEGIN [A-Z ]{0,30}PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]{0,30}PRIVATE KEY-----|$)/gu;
const IPV4 = /\b[0-9]{1,3}(?:\.[0-9]{1,3}){3}(?::[0-9]{1,5})?\b/gu;
const IPV6 = /(?:\[[A-Fa-f0-9:.%]+\]|(?<![A-Fa-f0-9:])(?:[A-Fa-f0-9]{0,4}:){2,7}[A-Fa-f0-9]{0,4})(?![A-Fa-f0-9:])/gu;
export const DIAG_KINDS = new Set(["crash","hang","lag","memory","feature"]);

// Is there room for one more report in the day's folder? Crashes have a reserve of their own (mod 2.1.186): a phone that
// froze twenty times could not tell about its crash that day. names: the folder's files, a crash ends in «-crash.json.gz».
export function reportRoom(names, install, kind, { perInstall = 20, perDay = 2000, crashes = 10, crashDay = 500 } = {}) {
  const crash = kind === "crash";
  const same = names.filter((n) => n.endsWith("-crash.json.gz") === crash);
  return same.length < (crash ? crashDay : perDay) &&
    same.filter((n) => n.startsWith(`${install}-`)).length < (crash ? crashes : perInstall);
}

export function safeDiagnosticText(value, limit = MESSAGE) {
  if (typeof value !== "string") return "";
  return value.slice(0, Math.max(limit,128_000))
    .replace(PRIVATE_KEY,"[redacted]")
    .replace(REDACT_FIELD,"[redacted]")
    .replace(URL,"[link omitted]")
    .replace(CREDENTIAL,"[redacted]")
    .replace(IPV4,"[address omitted]")
    .replace(IPV6,(candidate)=>isIP(candidate.replace(/^\[|\]$/g,"")) === 6 ? "[address omitted]" : candidate)
    .replace(/[\u0000-\u0008\u000B-\u001F\u007F]/gu,"")
    .slice(0,limit);
}

function boundedNumber(n,min,max) {
  return typeof n === "number" && Number.isFinite(n) && n >= min && n <= max ? n : undefined;
}
function shapedString(v, regex) {
  return typeof v === "string" && regex.test(v) ? v : undefined;
}

export function sanitizeDiagnostic(value) {
  if (!value || Array.isArray(value) || typeof value !== "object" || !DIAG_KINDS.has(value.kind)) return null;
  const install = shapedString(value.install,/^[A-Za-z0-9-]{8,64}$/);
  if (!install) return null;
  const buildStr = shapedString(String(value.build ?? ""),/^\d{1,12}$/);
  const number = (v) => boundedNumber(v,0,1e9);
  return {
    install, kind:value.kind, uid:shapedString(value.uid,/^\d{1,30}$/),   // 18.12: kept, reports are looked up by account
    device:shapedString(value.device,/^[A-Za-z][A-Za-z0-9 ,_-]{0,32}$/), app:value.app === "skyclient" ? "skyclient" : undefined,
    ver:shapedString(value.ver,/^\d+(?:\.\d+){0,3}$/), build:buildStr,
    version:shapedString(value.version,/^[0-9.() ]{1,32}$/),
    tiktok:shapedString(value.tiktok,/^\d+(?:\.\d+){0,3}$/),
    ios:shapedString(value.ios,/^\d+(?:\.\d+){0,3}$/),
    model:shapedString(value.model ?? value.device,/^[A-Za-z][A-Za-z0-9 ,_-]{0,32}$/),
    screen:shapedString(value.screen,/^[A-Za-z][A-Za-z0-9_.$]{0,80}$/),
    lang:shapedString(value.lang,/^[a-z]{2}(?:-[a-z]{2})?$/i),
    at:boundedNumber(value.at,0,1e13), mb:number(value.mb),
    manual:typeof value.manual==="boolean" ? value.manual : undefined,
    text:safeDiagnosticText(value.text), note:safeDiagnosticText(value.note,2000),
    health:value.health && typeof value.health==="object" ? {
      peakMB:number(value.health.peakMB), nowMB:number(value.health.nowMB),
      started:boundedNumber(value.health.started,0,1e13), alive:boundedNumber(value.health.alive,0,1e13),
      stopped:boundedNumber(value.health.stopped,0,1e13), stopReason:safeDiagnosticText(value.health.stopReason,300),
    } : undefined,
    tunnel:value.tunnel && typeof value.tunnel==="object" ? {
      error:safeDiagnosticText(value.tunnel.error,700), stopReason:safeDiagnosticText(value.tunnel.stopReason,300),
      coreRestarts:number(value.tunnel.coreRestarts),
    } : undefined,
    events:Array.isArray(value.events) ? value.events.slice(-60).map((e) => ({
      at:boundedNumber(e?.at,0,1e13),text:safeDiagnosticText(e?.text,400),
    })) : undefined,
  };
}

