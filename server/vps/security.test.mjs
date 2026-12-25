// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
import assert from "node:assert/strict";
import { randomBytes, createHash, generateKeyPairSync, sign, verify } from "node:crypto";
import test from "node:test";
import badges from "../badges-worker/worker.js";
import releases from "../releases-worker/worker.js";
import { handle, betaIdentity } from "./accounts.mjs";
import { responseSigner } from "./response-signing.mjs";
import { sanitizeDiagnostic, reportRoom } from "./diagnostics.mjs";
import { spawnSync } from "node:child_process";
import redirect from "../redirect-worker/worker.js";
import { createMusicProxy } from "./music-proxy.mjs";

class MemoryKV {
  constructor() { this.data = new Map(); }
  async put(key, value) { this.data.set(key, value); }
  async delete(key) { this.data.delete(key); }
  async list({ prefix = "" } = {}) {
    return { keys: [...this.data.keys()].filter((name) => name.startsWith(prefix)).map((name) => ({ name })), list_complete: true };
  }
  async get(key,type) {
    if (!this.data.has(key)) return null;
    const value = this.data.get(key);
    return type === "json" ? JSON.parse(value) : value;
  }
}
const fixture = () => ({
  BADGES: new MemoryKV(), ACCOUNTS: new MemoryKV(), RELEASES: new MemoryKV(),
  WRITE_TOKENS: randomBytes(25).toString("hex"), OWNER_WRITE_TOKEN: randomBytes(25).toString("hex"),
  ACCOUNT_ROLES: true,
});
const origin = "https://skytok.invalid";
const req = (path, method = "GET", data, headers = {}) => new Request(origin + path,
  { method, headers: { "content-type": "application/json", ...headers }, ...(data === undefined ? {} : { body: JSON.stringify(data) }) });
const bearer = (s) => ({ authorization: "Bearer " + s });
const hash = (v) => createHash("sha256").update(v).digest("hex");

test("profile writes require account verification, even with old settings", async () => {
  const env = fixture();
  await env.BADGES.put("verify", JSON.stringify({ enforce: false }));
  const r = await badges.fetch(req("/verify.json"), env);
  assert.equal((await r.json()).enforce, true);
  assert.equal((await badges.fetch(req("/me/2718", "PUT", { color: "#206040" }), env)).status, 428);
  const proof = randomBytes(32).toString("hex");
  await env.BADGES.put("vt:2718", JSON.stringify({ tokens: [{ h: hash(proof), at: Math.floor(Date.now()/1000) }] }));
  assert.equal((await badges.fetch(req("/me/2718", "PUT", { color: "#206040" }, { "x-skytok-verify": proof }), env)).status, 200);
  assert.equal(JSON.parse(await env.BADGES.get("me"))["2718"].color, "#206040");
});

test("global config uses owner authorization", async () => {
  const env = fixture();
  const data = { v: 1, flags: {}, strings: {} };
  assert.equal((await badges.fetch(req("/config.json", "PUT", data, bearer(env.WRITE_TOKENS)), env)).status, 403);
  assert.equal(await env.BADGES.get("config"), null);
  assert.equal((await badges.fetch(req("/config.json", "PUT", data, bearer(env.OWNER_WRITE_TOKEN)), env)).status, 200);
  assert.equal((await badges.fetch(req("/verify.json", "PUT", { enforce: true }, bearer(env.OWNER_WRITE_TOKEN)), env)).status, 200);
});

test("linked Telegram verifies only through the trusted bot channel", async () => {
  const env = fixture();
  const made = Math.floor(Date.now()/1000);
  const code = randomBytes(10).toString("hex");
  const holder = randomBytes(16).toString("hex");
  await env.ACCOUNTS.put("users/123", JSON.stringify({ handle:"test", tg:{ id:"789", proof:true } }));
  await env.BADGES.put("vtg:"+code, JSON.stringify({ uid:"123", holder, made }));
  await env.BADGES.put("vf:123", JSON.stringify({ asks:[{ holder, made, tg:{ code,made,ok:false } }] }));
  const url = "/verify/tg/" + code + "/ok";
  assert.equal((await badges.fetch(req(url, "POST", {tg_id:"789"}, bearer(env.WRITE_TOKENS)),env)).status,403);
  assert.equal((await badges.fetch(req(url, "POST", {tg_id:"789"}, bearer(env.WRITE_TOKENS)),env,{trustedLocalBot:true})).status,200);
  const checked = await badges.fetch(req("/verify/123/check","POST",{holder}),env);
  assert.equal(checked.status,200);
  assert.equal((await checked.json()).verified,true);
});

test("anonymous or non-owner app upload is denied before reading the body", async () => {
  const env = fixture();
  function upload() {
    let pulls = 0;
    const body = new ReadableStream({ pull(c) { pulls++; c.close(); } }, { highWaterMark: 0 });
    return { pulls: () => pulls, request: new Request(origin+"/beta/admin/apps/skyclient/upload", { method:"POST", body, duplex:"half" }) };
  }
  const guest = upload();
  assert.equal((await releases.fetch(guest.request, env)).status, 401);
  assert.equal(guest.pulls(),0);
  const tester = upload();
  assert.equal((await releases.fetch(tester.request, env, { trustedAccount: { role:"tester", name:"test" } })).status,403);
  assert.equal(tester.pulls(),0);
});

test("beta still distinguishes invited user and owner; unsigned legacy admin request is refused", async () => {
  const env = fixture();
  await env.RELEASES.put("beta/releases.json","[{\"version\":\"test\"}]");
  const read = await releases.fetch(req("/beta/releases.json"),env,{trustedAccount:{role:"tester",name:"test"}});
  assert.equal(read.status,200);
  assert.equal((await read.json())[0].version,"test");
  assert.equal((await releases.fetch(req("/beta/admin/tokens"),env,{trustedAccount:{role:"admin"}})).status,200);
  const mockCode = randomBytes(24).toString("hex").toUpperCase();
  env.ADMIN_TOKEN_SHA256=hash(mockCode);
  const unsigned=await releases.fetch(req("/beta/admin/tokens","GET",undefined,{...bearer(mockCode),"x-skytok-device":"D104ABBE-55DC-4FD3-8A23-CCB11A672E4B"}),env);
  assert.equal(unsigned.status,401);
  assert.equal((await unsigned.json()).error,"need_signature");
});

test("only login initiator can cancel a stored login", async () => {
  const env=fixture();
  const code="abcdef0123456789";
  const secret=randomBytes(32).toString("hex");
  await env.ACCOUNTS.put("login/"+code,JSON.stringify({h:hash(secret),at:Date.now()}));
  const options={local:false,ip:"127.0.0.1"};
  await handle(req("/account/login/cancel","POST",{code}),env,options);
  assert.notEqual((await env.ACCOUNTS.get("login/"+code,"json")).cancel,true);
  await handle(req("/account/login/cancel","POST",{code,secret}),env,options);
  assert.equal((await env.ACCOUNTS.get("login/"+code,"json")).cancel,true);
});

test("music key stays server-side while legacy bootstrap, search and HLS playback work", async () => {
  const key=randomBytes(20).toString("hex");
  const device="test-device-a";
  const seen=[];
  const mock=async (url,options) => {
    seen.push(url.pathname);
    assert.equal(url.origin,"https://music.invalid");
    assert.equal(options.headers["x-skytok-key"],key);
    assert.notEqual(options.headers["x-skytok-device"],device);
    assert.equal(options.redirect,"error");
    if (url.pathname.endsWith("/search")) return Response.json({items:[{id:"track123",title:"Test track",artist:"Artist",length:14,internal:key}]});
    if (url.pathname.endsWith("/resolve/track123")) return Response.json({url:"https://music.invalid/private/play.m3u8",hls:true});
    if (url.pathname.endsWith("play.m3u8")) return new Response("#EXTM3U\n#EXTINF:2,\nsample.mp3\n#EXT-X-ENDLIST",{headers:{"content-type":"application/vnd.apple.mpegurl"}});
    if (url.pathname.endsWith("sample.mp3")) return new Response("audio bytes",{headers:{"content-type":"audio/mpeg"}});
    assert.fail("unexpected provider path");
  };
  let now=Date.now();
  const proxy=createMusicProxy({origin,config:()=>({base:"https://music.invalid/api",key}),send:mock,now:()=>now});
  const boot=await (await proxy(req("/vmusic.json"))).json();
  assert.equal(boot.base,origin+"/vmusic");
  assert.notEqual(boot.key,key);
  const hdr={"x-skytok-device":device};
  const found=await (await proxy(req("/vmusic/search?q=test","GET",undefined,hdr))).text();
  assert.ok(found.includes("Test track"));
  assert.ok(!found.includes(key));
  const resolved=await (await proxy(req("/vmusic/resolve/track123","GET",undefined,hdr))).json();
  assert.equal(new URL(resolved.url).origin,origin);
  const manifest=await (await proxy(new Request(resolved.url))).text();
  const url=manifest.split("\n").find(x=>x.startsWith("https:"));
  assert.equal(new URL(url).origin,origin);
  assert.equal(await (await proxy(new Request(url))).text(),"audio bytes");
  now+=16*60_000;
  assert.equal((await proxy(new Request(url))).status,404);
  assert.equal((await proxy(req("/vmusic/favorites","POST",{}))).status,405);
  assert.equal(seen.length,4);
});


test("real VPS entry rejects non-owners and preserves public response over an isolated local socket", async () => {
  const { mkdtemp, rm, writeFile } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const { join } = await import("node:path");
  const { spawn } = await import("node:child_process");
  const { once } = await import("node:events");
  const tmp = await mkdtemp(join(tmpdir(),"sky-security-qa-"));
  const keyPath=join(tmp,"fixture.pem");
  const pair=generateKeyPairSync("ec",{namedCurve:"prime256v1"});
  await writeFile(keyPath,pair.privateKey.export({type:"pkcs8",format:"pem"}),{mode:0o600});
  const child = spawn(process.execPath,[new URL("./server.mjs",import.meta.url).pathname],{
    env:{ PATH:process.env.PATH, PORT:"0", SKYTOK_DATA:tmp, RESPONSE_SIGN_KEY:keyPath, PUBLIC_BASE:origin },
    stdio:["ignore","pipe","pipe"],
  });
  const errors = [];
  child.stderr.on("data", (chunk) => { errors.push(String(chunk)); });
  try {
    let output="";
    const address = await new Promise((resolve,reject) => {
      const timer=setTimeout(()=>reject(new Error("test server did not start")),4000);
      child.on("error",(error)=>{clearTimeout(timer);reject(error);});
      child.on("exit",()=>{clearTimeout(timer);reject(new Error("test server exited"));});
      child.stdout.on("data",(chunk)=>{
        output+=String(chunk);
        const m=output.match(/server on (127\.0\.0\.1:\d+)/);
        if(m){clearTimeout(timer);resolve("http://"+m[1]);}
      });
    });
    let r=await fetch(address+"/verify.json");
    assert.equal(r.status,200);
    const body=Buffer.from(await r.arrayBuffer());
    assert.equal(JSON.parse(body).enforce,true);
    assert.equal(verify("sha256",body,pair.publicKey,Buffer.from(r.headers.get("x-skytok-sig"),"base64")),true);
    r=await fetch(address+"/beta/admin/apps/skyclient/upload",{method:"POST",body:"x"});
    assert.equal(r.status,401);
    r=await fetch(address+"/account/me");
    assert.equal(r.status,401);
    assert.equal(errors.filter((line)=>!line.includes("response signing unavailable")).length,0);
  } finally {
    if (child.exitCode === null) {
      const exited = once(child,"exit");
      child.kill();
      await exited;
    }
    await rm(tmp,{recursive:true,force:true});
  }
});


test("owner can publish a regular IPA through the streaming release route into temporary storage", async () => {
  const { mkdtemp, readFile, rm } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const { join } = await import("node:path");
  const { spawnSync } = await import("node:child_process");
  const tmp = await mkdtemp(join(tmpdir(),"sky-release-qa-"));
  try {
    const ipa=join(tmp,"fixture.ipa");
    const build=spawnSync("python3",["-I","-c",[
      "import sys, plistlib, zipfile",
      "with zipfile.ZipFile(sys.argv[1], 'w', compression=zipfile.ZIP_STORED) as z:",
      "    z.writestr('Payload/Fixture.app/Info.plist', plistlib.dumps(dict(CFBundleIdentifier='com.example.fixture', CFBundleShortVersionString='1.2.3', CFBundleVersion='7')))",
      "    z.writestr('Payload/Fixture.app/readme.txt', b'fixture\\n' * 310)",
    ].join("\n"),ipa]);
    assert.equal(build.status,0);
    const original=await readFile(ipa);
    const env=fixture();
    env.RELEASES.dir=join(tmp,"releases");
    const url=origin+"/beta/admin/apps/skyclient/upload?channel=beta";
    const source=new ReadableStream({ start(c) {
      for(let i=0;i<original.length;i+=512) c.enqueue(original.subarray(i,i+512));
      c.close();
    }});
    const result=await releases.fetch(new Request(url,{method:"POST",body:source,duplex:"half",
      headers:{ "content-length": String(original.length) }}),env,{trustedAccount:{role:"admin"}});
    assert.equal(result.status,200);
    const exported=await result.json();
    assert.equal(exported.version,"1.2.3");
    assert.equal(exported.ipa.sha256,hash(original));
    assert.deepEqual(await readFile(join(env.RELEASES.dir,"apps","skyclient","beta","files",exported.ipa.name)),original);
  } finally {
    await rm(tmp,{recursive:true,force:true});
  }
});


test("owner promos and grant history are not delegated with ordinary badge administration", async () => {
  const env = fixture();
  const ordinary = bearer(env.WRITE_TOKENS), owner = bearer(env.OWNER_WRITE_TOKEN);
  const own = await badges.fetch(req("/promo", "POST", { badges:["supporter"] }, owner), env);
  assert.equal(own.status,200);
  const { code: ownerPromo } = await own.json();
  const publicAdminView = await (await badges.fetch(req("/promo.json","GET",undefined,ordinary),env)).json();
  assert.equal(Object.hasOwn(publicAdminView,ownerPromo),false);
  assert.equal((await badges.fetch(req("/promo/"+ownerPromo+"/revoke","POST",{},ordinary),env)).status,403);
  assert.equal((await badges.fetch(req("/grantlog/123","PUT",{bid:"supporter",src:"panel"},ordinary),env)).status,403);
  const regular = await badges.fetch(req("/promo","POST",{ badges:["bughunter"] },ordinary),env);
  assert.equal(regular.status,200);
  const {code: regularPromo}=await regular.json();
  assert.equal((await badges.fetch(req("/promo/"+regularPromo+"/revoke","POST",{},ordinary),env)).status,200);
  // 25.12: the switch on a code's card
  const state=async()=>(await (await badges.fetch(req("/promo.json","GET",undefined,owner),env)).json());
  assert.equal((await state())[regularPromo].revoked,true);
  assert.equal((await badges.fetch(req("/promo/"+ownerPromo+"/enable","POST",{},ordinary),env)).status,403);
  assert.equal((await badges.fetch(req("/promo/"+regularPromo+"/enable","POST",{}),env)).status,401);
  assert.equal((await badges.fetch(req("/promo/"+regularPromo+"/enable","POST",{},ordinary),env)).status,200);
  const back=(await state())[regularPromo];
  assert.equal(back.revoked,false);
  assert.equal(Object.hasOwn(back,"revokedAt"),false);
});

test("delegated badge writers can add ordinary entries but cannot rewrite protected grant metadata", async () => {
  const env=fixture();
  const basic={_owner:"101","123":{badges:["supporter"],grants:{supporter:{by:"101",at:77}}}};
  await env.BADGES.put("badges",JSON.stringify(basic));
  const ordinary={...basic,"234":{badges:["bughunter"]}};
  const auth=bearer(env.WRITE_TOKENS);
  assert.equal((await badges.fetch(req("/badges.json","PUT",ordinary,auth),env)).status,200);
  const edit={...ordinary,"123":{...basic["123"],grants:{supporter:{by:"101",at:88}}}};
  assert.equal((await badges.fetch(req("/badges.json","PUT",edit,auth),env)).status,403);
  assert.equal(JSON.parse(await env.BADGES.get("badges"))["123"].grants.supporter.at,77);
});

test("configuration is monotonic, with safe idempotent retries", async () => {
  const env=fixture();
  const headers=bearer(env.OWNER_WRITE_TOKEN);
  const config={v:2,flags:{banner:true},strings:{}};
  assert.equal((await badges.fetch(req("/config.json","PUT",config,headers),env)).status,200);
  assert.equal((await badges.fetch(req("/config.json","PUT",config,headers),env)).status,200);
  assert.equal((await badges.fetch(req("/config.json","PUT",{...config,v:1},headers),env)).status,409);
  assert.equal((await badges.fetch(req("/config.json","PUT",{...config,flags:{banner:false}},headers),env)).status,409);
  assert.equal(JSON.parse(await env.BADGES.get("config")).flags.banner,true);
});

test("role comes from matching grants and current account/storage credentials", async () => {
  const env=fixture();
  const s=randomBytes(24).toString("hex");
  const vh=hash(randomBytes(32).toString("hex"));
  const at=Math.floor(Date.now()/1000);
  await env.ACCOUNTS.put("users/123",JSON.stringify({uid:"123",handle:"qa"}));
  await env.ACCOUNTS.put("sessions/"+hash(s),JSON.stringify({uid:"123",vh,at:new Date().toISOString()}));
  await env.BADGES.put("vt:123",JSON.stringify({tokens:[{h:vh,at}]}));
  const sameRole={_owner:"101","123":{badges:["developer"],grants:{developer:{by:"101"}}}};
  await env.BADGES.put("badges",JSON.stringify(sameRole));
  assert.equal((await betaIdentity(s,env)).role,"tester");
  const mismatched={_owner:"101","123":{badges:["developer"],grants:{beta:{by:"101"}}}};
  await env.BADGES.put("badges",JSON.stringify(mismatched));
  assert.equal((await betaIdentity(s,env)).error,"no_support");
  await env.BADGES.put("badges",JSON.stringify(sameRole));
  await env.BADGES.put("vt:123",JSON.stringify({tokens:[{h:vh,at:at-121*86400}]}));
  assert.equal((await betaIdentity(s,env)).error,"verify_required");
  await env.BADGES.put("vt:123",JSON.stringify({tokens:[{h:vh,at}]}));
  await env.ACCOUNTS.put("sessions/"+hash(s),JSON.stringify({uid:"123",vh,at:new Date(Date.now()-46*86400_000).toISOString()}));
  assert.equal((await betaIdentity(s,env)).error,"login_required");
  assert.equal((await handle(req("/account/me","GET",undefined,bearer(s)),env,{local:true,ip:"127.0.0.1"})).status,401);
});

test("legacy admin recognizes only enrolled P-256 owner devices and never auto-enrols", async () => {
  const env=fixture();
  const secret=randomBytes(25).toString("hex").toUpperCase();
  env.ADMIN_TOKEN_SHA256=hash(secret);
  const active=generateKeyPairSync("ec",{namedCurve:"prime256v1"});
  const other=generateKeyPairSync("ec",{namedCurve:"prime256v1"});
  const keyOf=({publicKey})=>{
    const jwk=publicKey.export({format:"jwk"});
    return Buffer.concat([Buffer.of(4),Buffer.from(jwk.x,"base64url"),Buffer.from(jwk.y,"base64url")]).toString("base64");
  };
  await env.RELEASES.put("admin/keys.json",JSON.stringify([keyOf(active)]));
  const tryDevice=async (pair)=>{
    const nonce=await (await releases.fetch(req("/beta/challenge"),env)).json();
    const path="/beta/admin/tokens";
    const signature=sign("sha256",Buffer.from([nonce.nonce,"GET",path].join("\n")),pair.privateKey).toString("base64");
    return releases.fetch(req(path,"GET",undefined,{
      ...bearer(secret),"x-skytok-device":"D104ABBE-55DC-4FD3-8A23-CCB11A672E4B", "x-skytok-key":keyOf(pair),
      "x-skytok-nonce":nonce.nonce,"x-skytok-sig":signature,
    }),env);
  };
  assert.equal((await releases.fetch(req("/beta/challenge"),fixture())).status,503);
  assert.equal((await tryDevice(active)).status,200);
  assert.equal((await tryDevice(other)).status,403);
  assert.deepEqual(await env.RELEASES.get("admin/keys.json","json"),[keyOf(active)]);
});

test("legacy v1 and scoped v2 signatures verify; unsuitable keys fail closed", () => {
  const pair=generateKeyPairSync("ec",{namedCurve:"prime256v1"});
  const body=Buffer.from('{"version":1}');
  const signer=responseSigner(pair.privateKey.export({format:"pem",type:"pkcs8"}),()=>100_000);
  const path="/config.json";
  const signed=signer({method:"GET",path,status:200,body});
  const v2=(route)=>{
    const context=[ "skytok-response-v2",signed["x-skytok-sig-v2-kid"],"GET",route,200,
      Number(signed["x-skytok-sig-v2-iat"]),Number(signed["x-skytok-sig-v2-exp"]) ];
    return Buffer.concat([Buffer.from(JSON.stringify(context)+"\n"),body]);
  };
  assert.equal(verify("sha256",body,pair.publicKey,Buffer.from(signed["x-skytok-sig"],"base64")),true);
  assert.equal(verify("sha256",v2(path),pair.publicKey,Buffer.from(signed["x-skytok-sig-v2"],"base64")),true);
  assert.equal(verify("sha256",v2("/verify.json"),pair.publicKey,Buffer.from(signed["x-skytok-sig-v2"],"base64")),false);
  assert.equal(Number(signed["x-skytok-sig-v2-exp"])-Number(signed["x-skytok-sig-v2-iat"]),600);
  const incompatible=generateKeyPairSync("ed25519").privateKey.export({format:"pem",type:"pkcs8"});
  assert.throws(()=>responseSigner(incompatible),/requires a P-256 key/);
});

test("viewer context and old redirect are not shared-cacheable", async () => {
  const env=fixture();
  const options={local:true,ip:"127.0.0.1"};
  const personal=await handle(req("/plike/123.json?me=456"),env,options);
  assert.match(personal.headers.get("cache-control"),/no-store/);
  assert.match(personal.headers.get("vary"),/x-skytok-verify/i);
  assert.match((await handle(req("/plike/123.json"),env,options)).headers.get("cache-control"),/public/);
  assert.match((await handle(req("/tg.json"),env,options)).headers.get("cache-control"),/no-store/);
  const legacy=await redirect.fetch(req("/releases.json"));
  assert.equal(legacy.status,308);
  assert.match(legacy.headers.get("cache-control"),/no-store/);
});


test("a day full of freezes leaves room for a crash, and crashes have their own limit", () => {
  const hangs = Array.from({ length: 20 }, (_, i) => `phone-one-${i}.json.gz`);
  assert.equal(reportRoom(hangs, "phone-one", "hang"), false);
  assert.equal(reportRoom(hangs, "phone-two", "hang"), true);
  assert.equal(reportRoom(hangs, "phone-one", "crash"), true);
  const crashes = Array.from({ length: 10 }, (_, i) => `phone-one-${i}-crash.json.gz`);
  assert.equal(reportRoom([...hangs, ...crashes], "phone-one", "crash"), false);
  assert.equal(reportRoom(crashes, "phone-one", "hang"), true);
  assert.equal(reportRoom(Array.from({ length: 2000 }, (_, i) => `other-${i}.json.gz`), "phone-one", "crash"), true);
});
test("diagnostics preserve troubleshooting context but not sensitive fields", () => {
  const credential=randomBytes(30).toString("hex");
  const input={kind:"crash",install:"fixture-install",ver:"2.3.1",uid:"1234",unknown:"not-allowed",
    text:"22:40:00 Core initialized\nAuthorization: Bearer "+credential+"\nStandalone connection note",
    events:[{ at:1240,text:"Setup finished" }]};
  const clean=sanitizeDiagnostic(input);
  assert.match(clean.text,/22:40:00 Core initialized/);
  assert.match(clean.text,/Standalone connection note/);
  assert.match(clean.text,/\[redacted\]/);
  assert.equal(clean.uid,"1234");
  assert.match(sanitizeDiagnostic({...input,text:"in AWEAwemeDetailTableViewControllerWithAVeryLongGeneratedClassNameForTesting on bar"}).text,/AWEAweme/);
  assert.equal(clean.unknown,undefined);
  assert.equal(JSON.stringify(clean).includes(credential),false);
  assert.equal(clean.events[0].text,"Setup finished");
});

test("publish source archive accepts ordinary exports, while private artifacts stay outside publication", () => {
  const code=[
    "import io, runpy, tarfile",
    "validate=runpy.run_path('server/vps/git-publish.py')['export_members']",
    "def package(name,data):",
    "    stream=io.BytesIO()",
    "    with tarfile.open(fileobj=stream,mode='w:gz') as f:",
    "        member=tarfile.TarInfo(name); member.size=len(data); f.addfile(member,io.BytesIO(data))",
    "    stream.seek(0)",
    "    return tarfile.open(fileobj=stream,mode='r:gz')",
    "with package('./src/fixture.m',b'// source code') as f:",
    "    assert len(validate(f))==1",
    "with package('./server/.env',b'local-only settings') as f:",
    "    try: validate(f)",
    "    except RuntimeError as err: assert str(err)=='unsafe publish archive'",
    "    else: raise AssertionError('private artifact was accepted')",
  ].join("\n");
  const result=spawnSync("python3",["-I","-c",code], {cwd:new URL("../../",import.meta.url),encoding:"utf8"});
  assert.equal(result.status,0,result.stderr);
});

test("missing signer leaves public service available and signed routes fail closed", async () => {
  const { mkdtemp, rm } = await import("node:fs/promises");
  const { tmpdir } = await import("node:os");
  const { join } = await import("node:path");
  const { spawn } = await import("node:child_process");
  const { once } = await import("node:events");
  const tmp = await mkdtemp(join(tmpdir(),"sky-signing-qa-"));
  const child = spawn(process.execPath,[new URL("./server.mjs",import.meta.url).pathname],{
    env:{ PATH:process.env.PATH, PORT:"0", SKYTOK_DATA:tmp, RESPONSE_SIGN_KEY:join(tmp,"missing.pem"), PUBLIC_BASE:origin },
    stdio:["ignore","pipe","pipe"],
  });
  child.stderr.resume();
  try {
    let output="";
    const address=await new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>reject(new Error("test server did not start")),4000);
      child.on("error",(error)=>{clearTimeout(timer);reject(error);});
      child.on("exit",()=>{clearTimeout(timer);reject(new Error("test server exited"));});
      child.stdout.on("data",(chunk)=>{
        output+=String(chunk);
        const m=output.match(/server on (127\.0\.0\.1:\d+)/);
        if(m){clearTimeout(timer);resolve("http://"+m[1]);}
      });
    });
    const pub=await fetch(address+"/releases.json");
    assert.equal(pub.status,200);
    const cfg=await fetch(address+"/config.json");
    assert.equal(cfg.status,503);
    assert.equal((await cfg.json()).error,"signing_unavailable");
    assert.match(cfg.headers.get("cache-control"),/no-store/);
    const mutation=await fetch(address+"/promo/redeem",{method:"POST",body:"{}"});
    assert.equal(mutation.status,503);
    assert.equal((await mutation.json()).error,"signing_unavailable");
  } finally {
    if (child.exitCode === null) {
      const exited = once(child,"exit"); child.kill(); await exited;
    }
    await rm(tmp,{recursive:true,force:true});
  }
});

