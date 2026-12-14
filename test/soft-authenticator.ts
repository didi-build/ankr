// A software passkey for tests: what a phone's authenticator does for WebAuthn, done with Web
// Crypto (an ES256 key pair) and CBOR from @simplewebauthn/server's helpers. It builds the same
// JSON the browser library sends (`RegistrationResponseJSON`, `AuthenticationResponseJSON`), so
// the sign-in handler tests run the real WebAuthn checks on fixtures made fresh for each test.
// Not a test file itself; used by test/worker-auth.test.ts.
import { createHash, randomBytes } from "node:crypto";

import { isoCBOR } from "@simplewebauthn/server/helpers";

const b64url = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64url");
const sha256 = (bytes: Uint8Array | string) =>
  new Uint8Array(createHash("sha256").update(bytes).digest());

/** Flags in authenticator data: user present, user verified, attested credential data. */
const UP = 0x01;
const UV = 0x04;
const AT = 0x40;

function uint32(value: number): Uint8Array {
  const bytes = new Uint8Array(4);
  new DataView(bytes.buffer).setUint32(0, value);
  return bytes;
}

function concat(...parts: Uint8Array[]): Uint8Array<ArrayBuffer> {
  const out = new Uint8Array(parts.reduce((sum, part) => sum + part.length, 0));
  let offset = 0;
  for (const part of parts) {
    out.set(part, offset);
    offset += part.length;
  }
  return out;
}

/** An ECDSA signature from Web Crypto (r | s, 32 bytes each) in the DER form WebAuthn uses. */
function toDer(raw: Uint8Array): Uint8Array {
  const integer = (bytes: Uint8Array) => {
    let start = 0;
    while (start < bytes.length - 1 && bytes[start] === 0) start += 1;
    let body = bytes.slice(start);
    if (body[0]! & 0x80) body = concat(new Uint8Array([0]), body);
    return concat(new Uint8Array([0x02, body.length]), body);
  };
  const sequence = concat(integer(raw.slice(0, 32)), integer(raw.slice(32)));
  return concat(new Uint8Array([0x30, sequence.length]), sequence);
}

export interface SoftPasskeyOptions {
  rpId: string;
  origin: string;
  /** Whether the authenticator reports user verification (a fingerprint). Default true. */
  userVerified?: boolean;
}

export class SoftPasskey {
  readonly credentialId = new Uint8Array(randomBytes(16));
  #keys: CryptoKeyPair | undefined;
  #counter = 0;
  #userHandle: Uint8Array | undefined;

  readonly options: SoftPasskeyOptions;

  constructor(options: SoftPasskeyOptions) {
    this.options = options;
  }

  get id(): string {
    return b64url(this.credentialId);
  }

  #flags(extra = 0): number {
    return UP | (this.options.userVerified === false ? 0 : UV) | extra;
  }

  /** Answers `navigator.credentials.create()` for registration options from the Worker. */
  async register(options: {
    challenge: string;
    user: { id: string };
  }): Promise<Record<string, unknown>> {
    this.#keys = await crypto.subtle.generateKey(
      { name: "ECDSA", namedCurve: "P-256" },
      true,
      ["sign", "verify"],
    );
    this.#userHandle = new Uint8Array(Buffer.from(options.user.id, "base64url"));
    const raw = new Uint8Array(
      await crypto.subtle.exportKey("raw", this.#keys.publicKey),
    );
    const cose = isoCBOR.encode(
      new Map<number, number | Uint8Array>([
        [1, 2], // kty: EC2
        [3, -7], // alg: ES256
        [-1, 1], // crv: P-256
        [-2, raw.slice(1, 33)],
        [-3, raw.slice(33, 65)],
      ]),
    );
    const idLength = new Uint8Array([
      this.credentialId.length >> 8,
      this.credentialId.length & 0xff,
    ]);
    const authData = concat(
      sha256(this.options.rpId),
      new Uint8Array([this.#flags(AT)]),
      uint32(this.#counter),
      new Uint8Array(16), // AAGUID: none
      idLength,
      this.credentialId,
      cose,
    );
    const attestationObject = isoCBOR.encode(
      new Map<string, string | Uint8Array | Map<string, string>>([
        ["fmt", "none"],
        ["attStmt", new Map<string, string>()],
        ["authData", authData],
      ]),
    );
    const clientDataJSON = this.#clientData("webauthn.create", options.challenge);
    return {
      id: this.id,
      rawId: this.id,
      type: "public-key",
      clientExtensionResults: {},
      response: {
        clientDataJSON: b64url(clientDataJSON),
        attestationObject: b64url(attestationObject),
        transports: ["internal", "hybrid"],
      },
    };
  }

  /** Answers `navigator.credentials.get()` for sign-in options from the Worker. */
  async signIn(options: { challenge: string }): Promise<Record<string, unknown>> {
    if (!this.#keys) throw new Error("register the soft passkey first");
    this.#counter += 1;
    const authData = concat(
      sha256(this.options.rpId),
      new Uint8Array([this.#flags()]),
      uint32(this.#counter),
    );
    const clientDataJSON = this.#clientData("webauthn.get", options.challenge);
    const signed = concat(authData, sha256(clientDataJSON));
    const raw = new Uint8Array(
      await crypto.subtle.sign(
        { name: "ECDSA", hash: "SHA-256" },
        this.#keys.privateKey,
        signed,
      ),
    );
    return {
      id: this.id,
      rawId: this.id,
      type: "public-key",
      clientExtensionResults: {},
      response: {
        clientDataJSON: b64url(clientDataJSON),
        authenticatorData: b64url(authData),
        signature: b64url(toDer(raw)),
        userHandle: this.#userHandle ? b64url(this.#userHandle) : undefined,
      },
    };
  }

  #clientData(type: string, challenge: string): Uint8Array {
    return new TextEncoder().encode(
      JSON.stringify({
        type,
        challenge,
        origin: this.options.origin,
        crossOrigin: false,
      }),
    );
  }
}
