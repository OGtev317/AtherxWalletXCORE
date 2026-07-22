export type AtheraMessagingKeyRecord = {
  version: number;
  algorithm: "P-256-ECDH-AES-GCM";
  messagingPublicKeyJwk: JsonWebKey;
  scanPublicKeyJwk: JsonWebKey;
  createdAt: string;
};

export type AtheraEncryptedMessagePackage = {
  version: 1;
  algorithm: "P-256-ECDH-AES-GCM";
  inboxTag: string;
  threadId: string;
  nullifier: string;
  encryptedEnvelopeHex: string;
  ciphertextHex: string;
};

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

export async function createMessagingIdentity(): Promise<{
  keyRecord: AtheraMessagingKeyRecord;
  privateKeys: { messagingPrivateKeyJwk: JsonWebKey; scanPrivateKeyJwk: JsonWebKey };
}> {
  const messagingPair = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" },
    true,
    ["deriveKey", "deriveBits"]
  );
  const scanPair = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" },
    true,
    ["deriveKey", "deriveBits"]
  );

  return {
    keyRecord: {
      version: 1,
      algorithm: "P-256-ECDH-AES-GCM",
      messagingPublicKeyJwk: await crypto.subtle.exportKey("jwk", messagingPair.publicKey),
      scanPublicKeyJwk: await crypto.subtle.exportKey("jwk", scanPair.publicKey),
      createdAt: new Date().toISOString()
    },
    privateKeys: {
      messagingPrivateKeyJwk: await crypto.subtle.exportKey("jwk", messagingPair.privateKey),
      scanPrivateKeyJwk: await crypto.subtle.exportKey("jwk", scanPair.privateKey)
    }
  };
}

export async function encryptAtheraMessage(input: {
  plaintext: string;
  recipientMessagingPublicKeyJwk: JsonWebKey;
  recipientScanPublicKeyJwk: JsonWebKey;
  senderWallet?: string;
  recipientWallet?: string;
  threadId?: string;
}): Promise<AtheraEncryptedMessagePackage> {
  const threadId = input.threadId ?? randomHex32();
  const messageNonce = crypto.getRandomValues(new Uint8Array(16));
  const envelopeNonce = crypto.getRandomValues(new Uint8Array(12));
  const messageIv = crypto.getRandomValues(new Uint8Array(12));

  const recipientMessagingPublicKey = await importPublicEcdhKey(input.recipientMessagingPublicKeyJwk);
  const recipientScanPublicKey = await importPublicEcdhKey(input.recipientScanPublicKeyJwk);

  const ephemeralMessagePair = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" },
    true,
    ["deriveKey", "deriveBits"]
  );
  const ephemeralScanPair = await crypto.subtle.generateKey(
    { name: "ECDH", namedCurve: "P-256" },
    true,
    ["deriveBits"]
  );

  const contentKey = await crypto.subtle.deriveKey(
    { name: "ECDH", public: recipientMessagingPublicKey },
    ephemeralMessagePair.privateKey,
    { name: "AES-GCM", length: 256 },
    false,
    ["encrypt", "decrypt"]
  );

  const scanBits = await crypto.subtle.deriveBits(
    { name: "ECDH", public: recipientScanPublicKey },
    ephemeralScanPair.privateKey,
    256
  );
  const scanSecret = await sha256(new Uint8Array(scanBits));
  const inboxTag = await digestHex(
    concatBytes(
      textEncoder.encode("athera-inbox-tag-v1"),
      scanSecret,
      messageNonce,
      hexToBytes(threadId)
    )
  );
  const nullifier = await digestHex(
    concatBytes(textEncoder.encode("athera-nullifier-v1"), scanSecret, messageNonce)
  );

  const ephemeralMessagePublicKeyJwk = await crypto.subtle.exportKey(
    "jwk",
    ephemeralMessagePair.publicKey
  );
  const ephemeralScanPublicKeyJwk = await crypto.subtle.exportKey(
    "jwk",
    ephemeralScanPair.publicKey
  );

  const ciphertext = new Uint8Array(
    await crypto.subtle.encrypt(
      { name: "AES-GCM", iv: messageIv },
      contentKey,
      textEncoder.encode(input.plaintext)
    )
  );

  const envelope = {
    version: 1,
    algorithm: "P-256-ECDH-AES-GCM",
    senderWallet: input.senderWallet ?? null,
    recipientWallet: input.recipientWallet ?? null,
    messageNonce: bytesToHex(messageNonce),
    messageIv: bytesToHex(messageIv),
    envelopeNonce: bytesToHex(envelopeNonce),
    ephemeralMessagePublicKeyJwk,
    ephemeralScanPublicKeyJwk,
    createdAt: new Date().toISOString()
  };

  return {
    version: 1,
    algorithm: "P-256-ECDH-AES-GCM",
    inboxTag,
    threadId,
    nullifier,
    encryptedEnvelopeHex: bytesToHex(textEncoder.encode(JSON.stringify(envelope))),
    ciphertextHex: bytesToHex(ciphertext)
  };
}

export async function decryptAtheraMessage(input: {
  encryptedEnvelopeHex: string;
  ciphertextHex: string;
  messagingPrivateKeyJwk: JsonWebKey;
}): Promise<string> {
  const envelope = JSON.parse(textDecoder.decode(hexToBytes(input.encryptedEnvelopeHex)));
  const privateKey = await crypto.subtle.importKey(
    "jwk",
    input.messagingPrivateKeyJwk,
    { name: "ECDH", namedCurve: "P-256" },
    false,
    ["deriveKey"]
  );
  const ephemeralPublicKey = await importPublicEcdhKey(envelope.ephemeralMessagePublicKeyJwk);
  const contentKey = await crypto.subtle.deriveKey(
    { name: "ECDH", public: ephemeralPublicKey },
    privateKey,
    { name: "AES-GCM", length: 256 },
    false,
    ["decrypt"]
  );
  const plaintextBytes = await crypto.subtle.decrypt(
    { name: "AES-GCM", iv: hexToBytes(envelope.messageIv) },
    contentKey,
    hexToBytes(input.ciphertextHex)
  );
  return textDecoder.decode(plaintextBytes);
}

export function encodeKeyForContract(publicKeyJwk: JsonWebKey): string {
  return bytesToHex(textEncoder.encode(JSON.stringify(publicKeyJwk)));
}

export function decodeKeyFromContract(value: string): JsonWebKey {
  return JSON.parse(textDecoder.decode(hexToBytes(value)));
}

async function importPublicEcdhKey(jwk: JsonWebKey): Promise<CryptoKey> {
  return crypto.subtle.importKey("jwk", jwk, { name: "ECDH", namedCurve: "P-256" }, false, []);
}

async function sha256(bytes: Uint8Array): Promise<Uint8Array> {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
}

async function digestHex(bytes: Uint8Array): Promise<string> {
  return bytesToHex(await sha256(bytes));
}

function concatBytes(...parts: Uint8Array[]): Uint8Array {
  const length = parts.reduce((total, part) => total + part.length, 0);
  const output = new Uint8Array(length);
  let offset = 0;
  for (const part of parts) {
    output.set(part, offset);
    offset += part.length;
  }
  return output;
}

function randomHex32(): string {
  return bytesToHex(crypto.getRandomValues(new Uint8Array(32)));
}

function bytesToHex(bytes: Uint8Array): string {
  return `0x${Array.from(bytes)
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("")}`;
}

function hexToBytes(hex: string): Uint8Array {
  const normalized = hex.startsWith("0x") ? hex.slice(2) : hex;
  if (normalized.length % 2 !== 0) throw new Error("Invalid hex string");
  const bytes = new Uint8Array(normalized.length / 2);
  for (let index = 0; index < normalized.length; index += 2) {
    bytes[index / 2] = Number.parseInt(normalized.slice(index, index + 2), 16);
  }
  return bytes;
}
