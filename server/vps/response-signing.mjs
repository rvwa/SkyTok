// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
// Response integrity: v1 signs the body for existing clients. v2 also binds the endpoint and a validity window.
import { createHash, createPrivateKey, createPublicKey, sign } from "node:crypto";

export function responseSigner(pem, clock = Date.now) {
  const key = createPrivateKey(pem);
  if (key.asymmetricKeyType !== "ec" || !["prime256v1","secp256r1"].includes(key.asymmetricKeyDetails?.namedCurve))
    throw new Error("response signer requires a P-256 key");
  const keyId = createHash("sha256").update(createPublicKey(key).export({format:"der",type:"spki"})).digest("hex").slice(0,24);
  const der = (bytes) => sign("sha256",bytes,{key,dsaEncoding:"der"}).toString("base64");
  return ({method,path,status,body}) => {
    const issued = Math.floor(clock()/1000);
    const expires = issued + 600;
    const context = Buffer.from(JSON.stringify(["skytok-response-v2",keyId,method,path,status,issued,expires]) + "\n");
    return {
      "x-skytok-sig": der(body),
      "x-skytok-sig-v2": der(Buffer.concat([context,body])),
      "x-skytok-sig-v2-kid": keyId,
      "x-skytok-sig-v2-iat": String(issued),
      "x-skytok-sig-v2-exp": String(expires),
    };
  };
}

