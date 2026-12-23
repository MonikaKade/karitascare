// Local cryptographic JWT verification tests. A temporary key pair and
// matching certificate are generated in memory; no Firebase certificate
// endpoint is contacted.
import { SignJWT } from "jose";
import { verifyFirebaseIdTokenWithCertificates } from "./firebase_auth.ts";

const TEST_PROJECT_ID = "karitascare";
const KID = "local-test-key";

const TEST_KEY_PAIR = await crypto.subtle.generateKey(
  {
    name: "RSASSA-PKCS1-v1_5",
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  },
  true,
  ["sign", "verify"],
);

function der(tag: number, value: Uint8Array): Uint8Array {
  const length = value.length;
  const lengthBytes = length < 128 ? [length] : (() => {
    const bytes: number[] = [];
    let remaining = length;
    while (remaining > 0) {
      bytes.unshift(remaining & 0xff);
      remaining >>>= 8;
    }
    return [0x80 | bytes.length, ...bytes];
  })();
  return new Uint8Array([tag, ...lengthBytes, ...value]);
}

function concat(...parts: Uint8Array[]): Uint8Array {
  const result = new Uint8Array(
    parts.reduce((size, part) => size + part.length, 0),
  );
  let offset = 0;
  for (const part of parts) {
    result.set(part, offset);
    offset += part.length;
  }
  return result;
}

function derInteger(value: number): Uint8Array {
  const bytes = value === 0 ? [0] : [];
  for (let remaining = value; remaining > 0; remaining >>>= 8) {
    bytes.unshift(remaining & 0xff);
  }
  if (bytes[0] & 0x80) bytes.unshift(0);
  return der(0x02, new Uint8Array(bytes));
}

const signatureAlgorithm = der(
  0x30,
  new Uint8Array([
    0x06,
    0x09,
    0x2a,
    0x86,
    0x48,
    0x86,
    0xf7,
    0x0d,
    0x01,
    0x01,
    0x0b,
    0x05,
    0x00,
  ]),
);

function certificateName(): Uint8Array {
  const commonName = der(
    0x30,
    concat(
      new Uint8Array([0x06, 0x03, 0x55, 0x04, 0x03]),
      der(0x0c, new TextEncoder().encode("KaritasCare Local Test")),
    ),
  );
  return der(0x30, der(0x31, commonName));
}

function certificateTime(date: Date): Uint8Array {
  const year = date.getUTCFullYear();
  const twoDigitYear = String(year % 100).padStart(2, "0");
  const value = `${year >= 2050 ? year : twoDigitYear}${
    String(date.getUTCMonth() + 1).padStart(2, "0")
  }${String(date.getUTCDate()).padStart(2, "0")}${
    String(date.getUTCHours()).padStart(2, "0")
  }${String(date.getUTCMinutes()).padStart(2, "0")}${
    String(date.getUTCSeconds()).padStart(2, "0")
  }Z`;
  return der(year >= 2050 ? 0x18 : 0x17, new TextEncoder().encode(value));
}

async function createTestCertificate(): Promise<string> {
  const now = new Date();
  const expires = new Date(now);
  expires.setUTCFullYear(expires.getUTCFullYear() + 1);
  const subject = certificateName();
  const publicKey = new Uint8Array(
    await crypto.subtle.exportKey("spki", TEST_KEY_PAIR.publicKey),
  );
  const tbsCertificate = der(
    0x30,
    concat(
      der(0xa0, derInteger(2)),
      derInteger(1),
      signatureAlgorithm,
      subject,
      der(0x30, concat(certificateTime(now), certificateTime(expires))),
      subject,
      publicKey,
    ),
  );
  const tbsBuffer = new ArrayBuffer(tbsCertificate.length);
  new Uint8Array(tbsBuffer).set(tbsCertificate);
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      TEST_KEY_PAIR.privateKey,
      tbsBuffer,
    ),
  );
  const certificate = der(
    0x30,
    concat(
      tbsCertificate,
      signatureAlgorithm,
      der(0x03, concat(new Uint8Array([0]), signature)),
    ),
  );
  const encoded = btoa(String.fromCharCode(...certificate));
  const lines = encoded.match(/.{1,64}/g)?.join("\n") ?? encoded;
  return `-----BEGIN CERTIFICATE-----\n${lines}\n-----END CERTIFICATE-----`;
}

const certificatePem = await createTestCertificate();

async function token(claims: Record<string, unknown> = {}): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  return await new SignJWT({
    sub: "test-user",
    user_id: "test-user",
    auth_time: now,
    ...claims,
  })
    .setProtectedHeader({ alg: "RS256", kid: KID, typ: "JWT" })
    .setIssuer(`https://securetoken.google.com/${TEST_PROJECT_ID}`)
    .setAudience(TEST_PROJECT_ID)
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(TEST_KEY_PAIR.privateKey);
}

const certificates = { [KID]: certificatePem };

Deno.test("verifies Firebase JWT with valid local RSA signature", async () => {
  const payload = await verifyFirebaseIdTokenWithCertificates(
    await token(),
    TEST_PROJECT_ID,
    certificates,
  );
  if (payload.sub !== "test-user") {
    throw new Error("Expected verified test user");
  }
});

Deno.test("rejects Firebase JWT with invalid signature", async () => {
  const other = await crypto.subtle.generateKey(
    {
      name: "RSASSA-PKCS1-v1_5",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const now = Math.floor(Date.now() / 1000);
  const invalid = await new SignJWT({ sub: "test-user", auth_time: now })
    .setProtectedHeader({ alg: "RS256", kid: KID })
    .setIssuer(`https://securetoken.google.com/${TEST_PROJECT_ID}`)
    .setAudience(TEST_PROJECT_ID).setIssuedAt(now).setExpirationTime(now + 3600)
    .sign(other.privateKey);
  await rejects(invalid);
});

async function rejects(value: string): Promise<void> {
  let rejected = false;
  try {
    await verifyFirebaseIdTokenWithCertificates(
      value,
      TEST_PROJECT_ID,
      certificates,
    );
  } catch {
    rejected = true;
  }
  if (!rejected) throw new Error("Expected JWT verification to reject");
}

Deno.test("rejects expired Firebase JWT", async () => {
  const now = Math.floor(Date.now() / 1000);
  const expired = await new SignJWT({ sub: "test-user", auth_time: now - 100 })
    .setProtectedHeader({ alg: "RS256", kid: KID })
    .setIssuer(`https://securetoken.google.com/${TEST_PROJECT_ID}`).setAudience(
      TEST_PROJECT_ID,
    )
    .setIssuedAt(now - 100).setExpirationTime(now - 50)
    .sign(TEST_KEY_PAIR.privateKey);
  await rejects(expired);
});

Deno.test("rejects Firebase JWT with wrong issuer", async () => {
  const wrongIssuer = await new SignJWT({
    sub: "test-user",
    auth_time: Math.floor(Date.now() / 1000),
  })
    .setProtectedHeader({ alg: "RS256", kid: KID }).setIssuer(
      "https://securetoken.google.com/wrong-project",
    )
    .setAudience(TEST_PROJECT_ID).setIssuedAt().setExpirationTime("1h")
    .sign(TEST_KEY_PAIR.privateKey);
  await rejects(wrongIssuer);
});

Deno.test("rejects Firebase JWT with wrong audience", async () => {
  const wrongAudience = await new SignJWT({
    sub: "test-user",
    auth_time: Math.floor(Date.now() / 1000),
  })
    .setProtectedHeader({ alg: "RS256", kid: KID }).setIssuer(
      `https://securetoken.google.com/${TEST_PROJECT_ID}`,
    )
    .setAudience("wrong-project").setIssuedAt().setExpirationTime("1h")
    .sign(TEST_KEY_PAIR.privateKey);
  await rejects(wrongAudience);
});
