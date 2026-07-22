import 'dotenv/config';
import express from 'express';
import cors from 'cors';
import { createHash, randomBytes, randomUUID } from 'crypto';
import { promises as fs } from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import { ethers } from 'ethers';

const app = express();
app.use(cors());
app.use(express.json({ limit: '1mb' }));

const port = Number(process.env.PORT || 8787);
const thirdwebClientId = process.env.THIRDWEB_CLIENT_ID || '';
const thirdwebSecretKey = process.env.THIRDWEB_SECRET_KEY || '';
const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const dataDir = path.join(__dirname, 'data');
const freelanceStorePath = path.join(dataDir, 'freelance-milestones.json');
const passportChallengeStorePath = path.join(dataDir, 'passport-challenges.json');
const passportVerificationStorePath = path.join(dataDir, 'passport-verifications.json');
const evmAddressPattern = /^0x[a-fA-F0-9]{40}$/;
const bytes32Pattern = /^0x[a-fA-F0-9]{64}$/;
const txHashPattern = /^0x[a-fA-F0-9]{64}$/;
const allowedFreelanceStatuses = new Set(['draft', 'funded', 'delivered', 'approved', 'claimed', 'failed']);
const allowedStatusTransitions = {
  draft: new Set(['draft', 'funded', 'failed']),
  funded: new Set(['funded', 'delivered', 'failed']),
  delivered: new Set(['delivered', 'approved', 'failed']),
  approved: new Set(['approved', 'claimed']),
  claimed: new Set(['claimed']),
  failed: new Set(['failed'])
};
const passportChallengePrompts = [
  {
    title: 'Blink twice',
    instruction: 'Blink twice, then look directly into the camera.'
  },
  {
    title: 'Turn left',
    instruction: 'Turn your head slightly left, then return to center.'
  },
  {
    title: 'Smile check',
    instruction: 'Smile clearly for one second, then relax.'
  },
  {
    title: 'Nod once',
    instruction: 'Nod once, then hold your face centered.'
  }
];
const atheraChainId = Number(process.env.ATHERA_CHAIN_ID || 1517);
const atheraPassportRegistry = process.env.ATHERA_PASSPORT_REGISTRY || '0xA33c065d38c7AEb5d2f046E883888Cd441809c9D';
const atheraRARXToken = process.env.ATHERA_RARX_TOKEN || '0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c';
const atheraPassportTreasury = process.env.ATHERA_PASSPORT_TREASURY || '0x7a595334e59f7E5D703550210cb55c1d4448C57F';
const passportRequiredFeeRARX = process.env.ATHERA_PASSPORT_REQUIRED_FEE_RARX || '358';
const passportRequiredFeeBaseUnits = ethers.parseUnits(passportRequiredFeeRARX, 18).toString();
const passportVerificationLevel = Number(process.env.ATHERA_PASSPORT_VERIFICATION_LEVEL || 1);
const passportExpirationSeconds = Number(process.env.ATHERA_PASSPORT_EXPIRATION_SECONDS || 365 * 24 * 60 * 60);
const passportAuthorizationTTLSeconds = Number(process.env.ATHERA_PASSPORT_AUTHORIZATION_TTL_SECONDS || 10 * 60);
const passportChallengeTTLSeconds = Number(process.env.ATHERA_PASSPORT_CHALLENGE_TTL_SECONDS || 10 * 60);
const requirePassportPaymentTx = process.env.ATHERA_PASSPORT_REQUIRE_PAYMENT_TX === '1';
const passportIssuerPrivateKey = normalizePrivateKey(process.env.ATHERA_PASSPORT_ISSUER_PRIVATE_KEY || '');
const passportAuthorizationTypehash = ethers.keccak256(ethers.toUtf8Bytes('ATHERA_PASSPORT_RARX_AUTHORIZATION'));
const transferEventTopic = ethers.id('Transfer(address,address,uint256)');

if (!thirdwebClientId || !thirdwebSecretKey) {
  console.warn('[warn] THIRDWEB_CLIENT_ID or THIRDWEB_SECRET_KEY is missing. thirdweb calls will fail.');
}

if (!passportIssuerPrivateKey) {
  console.warn('[warn] ATHERA_PASSPORT_ISSUER_PRIVATE_KEY is missing. Passport authorization signing will fail.');
}

function normalizeAddress(value) {
  if (typeof value !== 'string') {
    return '';
  }
  return value.trim();
}

function normalizeOptionalString(value) {
  if (typeof value !== 'string') {
    return null;
  }
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

function normalizeRequiredString(value) {
  if (typeof value !== 'string') {
    return '';
  }
  return value.trim();
}

function isValidEVMAddress(value) {
  return evmAddressPattern.test(normalizeAddress(value));
}

function isValidBytes32(value) {
  return typeof value === 'string' && bytes32Pattern.test(value.trim());
}

function isValidTxHash(value) {
  return typeof value === 'string' && txHashPattern.test(value.trim());
}

function normalizePrivateKey(value) {
  if (typeof value !== 'string') {
    return '';
  }
  const trimmed = value.trim();
  if (!trimmed) {
    return '';
  }
  const withoutPrefix = trimmed.startsWith('0x') ? trimmed.slice(2) : trimmed;
  return /^[a-fA-F0-9]{64}$/.test(withoutPrefix) ? `0x${withoutPrefix}` : '';
}

function parseDateOrDefault(value, fallback = new Date()) {
  const parsed = new Date(value);
  return Number.isNaN(parsed.getTime()) ? fallback : parsed;
}

function serializeMilestone(item) {
  return {
    ...item,
    dueDate: new Date(item.dueDate).toISOString(),
    createdAt: new Date(item.createdAt).toISOString(),
    statusUpdatedAt: new Date(item.statusUpdatedAt).toISOString()
  };
}

async function readFreelanceMilestones() {
  await fs.mkdir(dataDir, { recursive: true });
  try {
    const raw = await fs.readFile(freelanceStorePath, 'utf8');
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch (error) {
    if (error.code === 'ENOENT') {
      return [];
    }
    throw error;
  }
}

async function writeFreelanceMilestones(items) {
  await fs.mkdir(dataDir, { recursive: true });
  await fs.writeFile(freelanceStorePath, JSON.stringify(items, null, 2), 'utf8');
}

async function readJsonArray(filePath) {
  await fs.mkdir(dataDir, { recursive: true });
  try {
    const raw = await fs.readFile(filePath, 'utf8');
    const parsed = JSON.parse(raw);
    return Array.isArray(parsed) ? parsed : [];
  } catch (error) {
    if (error.code === 'ENOENT') {
      return [];
    }
    throw error;
  }
}

async function writeJsonArray(filePath, items) {
  await fs.mkdir(dataDir, { recursive: true });
  await fs.writeFile(filePath, JSON.stringify(items, null, 2), 'utf8');
}

function randomBytes32() {
  return `0x${randomBytes(32).toString('hex')}`;
}

function sha256Bytes32(parts) {
  const hash = createHash('sha256');
  for (const part of parts) {
    hash.update(String(part));
    hash.update('|');
  }
  return `0x${hash.digest('hex')}`;
}

function nowUnix() {
  return Math.floor(Date.now() / 1000);
}

function choosePassportPrompt() {
  const index = Math.floor(Math.random() * passportChallengePrompts.length);
  return passportChallengePrompts[index];
}

function normalizeHexLower(value) {
  return String(value || '').toLowerCase();
}

function topicAddress(topic) {
  return `0x${String(topic || '').slice(-40)}`.toLowerCase();
}

function padUint256(value) {
  return BigInt(value).toString(16).padStart(64, '0');
}

function padAddress(address) {
  return normalizeAddress(address).replace(/^0x/i, '').padStart(64, '0');
}

function uintFromHex(value) {
  return Number(BigInt(value || '0x0'));
}

function passportStatusName(value) {
  switch (Number(value)) {
    case 1:
      return 'Active';
    case 2:
      return 'Revoked';
    case 3:
      return 'Expired';
    default:
      return 'None';
  }
}

function avatarKindName(value) {
  switch (Number(value)) {
    case 1:
      return 'URI';
    case 2:
      return 'NFT';
    default:
      return 'None';
  }
}

function passportAuthorizationDigest({
  account,
  proofHash,
  nullifierHash,
  paidAmount,
  paymentReference,
  verificationLevel,
  expiresAt,
  deadline
}) {
  const encoded = ethers.AbiCoder.defaultAbiCoder().encode(
    [
      'bytes32',
      'uint256',
      'address',
      'address',
      'bytes32',
      'bytes32',
      'uint256',
      'bytes32',
      'uint8',
      'uint64',
      'uint256'
    ],
    [
      passportAuthorizationTypehash,
      BigInt(atheraChainId),
      atheraPassportRegistry,
      account,
      proofHash,
      nullifierHash,
      BigInt(paidAmount),
      paymentReference,
      verificationLevel,
      expiresAt,
      deadline
    ]
  );
  return ethers.keccak256(encoded);
}

function thirdwebHeaders({ authToken, includeSDK = false } = {}) {
  const headers = {
    'Content-Type': 'application/json',
    'x-client-id': thirdwebClientId,
    'x-secret-key': thirdwebSecretKey
  };

  if (authToken) {
    headers.Authorization = authToken.startsWith('Bearer ') ? authToken : `Bearer ${authToken}`;
  }

  if (includeSDK) {
    headers['x-sdk-name'] = 'athera-backend';
    headers['x-sdk-platform'] = 'node';
    headers['x-sdk-os'] = process.platform;
  }

  return headers;
}

async function proxyJson(url, { method = 'POST', body, authToken, includeSDK = false } = {}) {
  const response = await fetch(url, {
    method,
    headers: thirdwebHeaders({ authToken, includeSDK }),
    body: body === undefined ? undefined : JSON.stringify(body)
  });

  const text = await response.text();
  let parsed;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    parsed = { raw: text };
  }

  return {
    status: response.status,
    body: parsed
  };
}

async function fetchRpcValue(method, params = []) {
  const rpcUrls = [
    process.env.ATHERA_RPC_URL,
    'https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc',
    'http://18.189.194.157:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc'
  ].filter(Boolean);

  let lastError = null;

  for (const rpcUrl of rpcUrls) {
    try {
      const response = await fetch(rpcUrl, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          jsonrpc: '2.0',
          id: 1,
          method,
          params
        })
      });

      const text = await response.text();
      let data = null;
      try {
        data = text ? JSON.parse(text) : {};
      } catch {
        data = { raw: text };
      }

      if (response.ok && !data.error) {
        return data.result;
      }

      lastError = new Error(data?.error?.message || `RPC request failed for ${method}`);
    } catch (error) {
      lastError = error;
    }
  }

  throw lastError || new Error(`RPC request failed for ${method}`);
}

async function ethCall(to, data) {
  return fetchRpcValue('eth_call', [{ to, data }, 'latest']);
}

async function fetchPassportSecurityRecord(walletAddress) {
  const normalizedWallet = normalizeAddress(walletAddress);
  if (!isValidEVMAddress(normalizedWallet)) {
    throw new Error('Valid walletAddress is required.');
  }

  const passportOfData = `0x5d1c2634${padAddress(normalizedWallet)}`;
  const validData = `0x5e197a0f${padAddress(normalizedWallet)}`;
  const [passportIdHex, isValidHex] = await Promise.all([
    ethCall(atheraPassportRegistry, passportOfData),
    ethCall(atheraPassportRegistry, validData)
  ]);

  const passportId = uintFromHex(passportIdHex);
  const isValid = BigInt(isValidHex || '0x0') === 1n;
  if (passportId === 0) {
    return {
      found: false,
      passportId: '0',
      wallet: normalizedWallet,
      valid: false,
      status: 'NotFound'
    };
  }

  const passportData = `0xcb22f5fd${padUint256(passportId)}`;
  const passportHex = await ethCall(atheraPassportRegistry, passportData);
  const decoded = ethers.AbiCoder.defaultAbiCoder().decode(
    [
      'uint256',
      'address',
      'bytes32',
      'uint8',
      'address',
      'uint8',
      'bytes32',
      'uint64',
      'uint64',
      'uint64',
      'uint8',
      'string',
      'address',
      'uint256',
      'uint64'
    ],
    passportHex
  );

  return {
    found: true,
    passportId: decoded[0].toString(),
    wallet: decoded[1],
    proofHash: decoded[2],
    valid: isValid,
    status: passportStatusName(decoded[3]),
    issuer: decoded[4],
    verificationLevel: Number(decoded[5]),
    nullifierHash: decoded[6],
    createdAt: new Date(Number(decoded[7]) * 1000).toISOString(),
    updatedAt: new Date(Number(decoded[8]) * 1000).toISOString(),
    expiresAt: new Date(Number(decoded[9]) * 1000).toISOString(),
    avatarKind: avatarKindName(decoded[10]),
    avatarURI: decoded[11],
    avatarNFTContract: decoded[12],
    avatarNFTTokenId: decoded[13].toString(),
    avatarUpdatedAt: Number(decoded[14]) === 0 ? null : new Date(Number(decoded[14]) * 1000).toISOString()
  };
}

async function verifyRARXPayment({ transactionHash, walletAddress, minimumAmount }) {
  if (!isValidTxHash(transactionHash)) {
    return {
      ok: false,
      status: 'missing',
      message: 'A valid rARX payment transaction hash is required.'
    };
  }

  const receipt = await fetchRpcValue('eth_getTransactionReceipt', [transactionHash]);
  if (!receipt) {
    return {
      ok: false,
      status: 'pending',
      message: 'Payment transaction receipt is not available yet.'
    };
  }
  if (normalizeHexLower(receipt.status) !== '0x1') {
    return {
      ok: false,
      status: 'failed',
      message: 'Payment transaction failed on-chain.'
    };
  }

  const walletLower = normalizeAddress(walletAddress).toLowerCase();
  const treasuryLower = normalizeAddress(atheraPassportTreasury).toLowerCase();
  const tokenLower = normalizeAddress(atheraRARXToken).toLowerCase();
  const minimum = BigInt(minimumAmount);

  for (const log of receipt.logs || []) {
    if (normalizeHexLower(log.address) !== tokenLower) {
      continue;
    }
    const topics = log.topics || [];
    if (
      normalizeHexLower(topics[0]) !== transferEventTopic.toLowerCase()
      || topicAddress(topics[1]) !== walletLower
      || topicAddress(topics[2]) !== treasuryLower
    ) {
      continue;
    }
    const amount = BigInt(log.data || '0x0');
    if (amount >= minimum) {
      return {
        ok: true,
        status: 'confirmed',
        amount: amount.toString(),
        transactionHash
      };
    }
  }

  return {
    ok: false,
    status: 'not_found',
    message: 'No matching rARX transfer to the Passport treasury was found in that transaction.'
  };
}

app.get('/healthz', (_req, res) => {
  res.json({
    ok: true,
    service: 'atherx-thirdweb-backend',
    hasClientID: Boolean(thirdwebClientId),
    hasSecretKey: Boolean(thirdwebSecretKey),
    passport: {
      registry: atheraPassportRegistry,
      hasIssuerKey: Boolean(passportIssuerPrivateKey),
      requirePaymentTx: requirePassportPaymentTx
    }
  });
});

app.get('/api/athera-live', async (_req, res) => {
  try {
    const [blockHex, chainHex] = await Promise.all([
      fetchRpcValue('eth_blockNumber'),
      fetchRpcValue('eth_chainId')
    ]);

    res.json({
      ok: true,
      status: 'live',
      blockNumber: parseInt(blockHex, 16),
      blockHex,
      chainId: parseInt(chainHex, 16),
      chainHex,
      updatedAt: new Date().toISOString()
    });
  } catch (error) {
    res.status(502).json({
      ok: false,
      status: 'offline',
      message: error instanceof Error ? error.message : 'Unable to reach Athera RPC'
    });
  }
});

app.post('/api/thirdweb/auth/initiate', async (req, res) => {
  const result = await proxyJson('https://api.thirdweb.com/v1/auth/initiate', { body: req.body });
  res.status(result.status).json(result.body);
});

app.post('/api/thirdweb/auth/complete', async (req, res) => {
  const result = await proxyJson('https://api.thirdweb.com/v1/auth/complete', { body: req.body });
  res.status(result.status).json(result.body);
});

app.post('/api/thirdweb/transactions', async (req, res) => {
  const authHeader = req.header('Authorization') || '';
  const result = await proxyJson('https://api.thirdweb.com/v1/transactions', {
    body: req.body,
    authToken: authHeader
  });
  res.status(result.status).json(result.body);
});

app.get('/api/thirdweb/transactions/:id', async (req, res) => {
  const authHeader = req.header('Authorization') || '';
  const result = await proxyJson(`https://api.thirdweb.com/v1/transactions/${req.params.id}`, {
    method: 'GET',
    authToken: authHeader
  });
  res.status(result.status).json(result.body);
});

app.post('/api/thirdweb/onramp/prepare', async (req, res) => {
  const result = await proxyJson('https://bridge.thirdweb.com/v1/onramp/prepare', {
    body: req.body,
    includeSDK: true
  });
  res.status(result.status).json(result.body);
});

app.get('/api/passport/config', (_req, res) => {
  res.json({
    chainId: atheraChainId,
    registryAddress: atheraPassportRegistry,
    rARXToken: atheraRARXToken,
    treasury: atheraPassportTreasury,
    requiredFeeRARX: passportRequiredFeeRARX,
    requiredFeeBaseUnits: passportRequiredFeeBaseUnits,
    verificationLevel: passportVerificationLevel,
    paymentMode: 'AuthorizedIssuer',
    requirePaymentTx: requirePassportPaymentTx,
    hasIssuerKey: Boolean(passportIssuerPrivateKey)
  });
});

app.get('/api/passport/security', async (req, res) => {
  const walletAddress = normalizeAddress(req.query?.walletAddress);
  if (!isValidEVMAddress(walletAddress)) {
    return res.status(400).json({ message: 'Valid walletAddress query parameter is required.' });
  }

  try {
    const record = await fetchPassportSecurityRecord(walletAddress);
    res.json({
      ok: true,
      chainId: atheraChainId,
      registry: atheraPassportRegistry,
      source: 'Athera Passport Registry',
      securityUse: 'Avalanche-first wallet access credential',
      walletAddress,
      passport: record,
      access: {
        allowProtectedAction: record.valid,
        reason: record.valid
          ? 'Active Athera Passport found for this wallet.'
          : 'No active, unexpired Athera Passport found for this wallet.'
      },
      integration: {
        startingChain: 'Avalanche',
        recommendedCheck: 'Call this endpoint before protected dApp actions, then re-check on high-risk actions.',
        futurePath: 'Mirror or attest Passport status to Avalanche L1s with ICM after the Athera-native flow is stable.'
      },
      checkedAt: new Date().toISOString()
    });
  } catch (error) {
    res.status(502).json({
      ok: false,
      message: error instanceof Error ? error.message : 'Unable to read Athera Passport registry.'
    });
  }
});

app.post('/api/passport/challenge', async (req, res) => {
  const walletAddress = normalizeAddress(req.body?.walletAddress);
  if (!isValidEVMAddress(walletAddress)) {
    return res.status(400).json({ message: 'Valid walletAddress is required.' });
  }

  const prompt = choosePassportPrompt();
  const createdAt = new Date();
  const expiresAt = new Date(createdAt.getTime() + passportChallengeTTLSeconds * 1000);
  const challenge = {
    id: randomUUID(),
    walletAddress,
    promptTitle: prompt.title,
    promptInstruction: prompt.instruction,
    nonce: randomBytes32(),
    createdAt: createdAt.toISOString(),
    expiresAt: expiresAt.toISOString(),
    status: 'open'
  };

  const challenges = await readJsonArray(passportChallengeStorePath);
  challenges.push(challenge);
  await writeJsonArray(passportChallengeStorePath, challenges.slice(-500));

  res.status(201).json(challenge);
});

app.post('/api/passport/verify', async (req, res) => {
  const walletAddress = normalizeAddress(req.body?.walletAddress);
  const challengeId = normalizeRequiredString(req.body?.challengeId);
  const selfieHash = normalizeRequiredString(req.body?.selfieHash);
  const livenessCompleted = Boolean(req.body?.livenessCompleted);

  if (!isValidEVMAddress(walletAddress)) {
    return res.status(400).json({ message: 'Valid walletAddress is required.' });
  }
  if (!challengeId || !isValidBytes32(selfieHash)) {
    return res.status(400).json({ message: 'challengeId and valid selfieHash are required.' });
  }
  if (!livenessCompleted) {
    return res.status(400).json({ message: 'Liveness challenge must be completed.' });
  }

  const challenges = await readJsonArray(passportChallengeStorePath);
  const challengeIndex = challenges.findIndex((item) => item.id === challengeId);
  const challenge = challenges[challengeIndex];
  if (!challenge) {
    return res.status(404).json({ message: 'Passport challenge was not found.' });
  }
  if (normalizeAddress(challenge.walletAddress).toLowerCase() !== walletAddress.toLowerCase()) {
    return res.status(403).json({ message: 'Challenge does not belong to this wallet.' });
  }
  if (new Date(challenge.expiresAt).getTime() < Date.now()) {
    return res.status(410).json({ message: 'Passport challenge expired.' });
  }

  const createdAtUnix = nowUnix();
  const expiresAt = createdAtUnix + passportExpirationSeconds;
  const verification = {
    id: randomUUID(),
    walletAddress,
    challengeId,
    promptTitle: challenge.promptTitle,
    selfieHash,
    proofHash: sha256Bytes32([
      'athera-passport-proof',
      atheraChainId,
      atheraPassportRegistry,
      walletAddress.toLowerCase(),
      selfieHash,
      challenge.nonce
    ]),
    nullifierHash: sha256Bytes32([
      'athera-passport-nullifier',
      walletAddress.toLowerCase(),
      selfieHash
    ]),
    paymentReference: randomBytes32(),
    paidAmount: passportRequiredFeeBaseUnits,
    requiredFeeRARX: passportRequiredFeeRARX,
    verificationLevel: passportVerificationLevel,
    expiresAt,
    createdAt: new Date().toISOString(),
    status: 'verified'
  };

  challenges[challengeIndex] = {
    ...challenge,
    status: 'verified',
    verifiedAt: verification.createdAt
  };
  const verifications = await readJsonArray(passportVerificationStorePath);
  verifications.push(verification);

  await Promise.all([
    writeJsonArray(passportChallengeStorePath, challenges),
    writeJsonArray(passportVerificationStorePath, verifications.slice(-500))
  ]);

  res.status(201).json(verification);
});

app.post('/api/passport/authorize', async (req, res) => {
  const walletAddress = normalizeAddress(req.body?.walletAddress);
  const verificationId = normalizeRequiredString(req.body?.verificationId);
  const paymentTransactionHash = normalizeOptionalString(req.body?.paymentTransactionHash);

  if (!isValidEVMAddress(walletAddress) || !verificationId) {
    return res.status(400).json({ message: 'walletAddress and verificationId are required.' });
  }
  if (!passportIssuerPrivateKey) {
    return res.status(503).json({
      message: 'Passport issuer signing is not configured.',
      requiredEnv: 'ATHERA_PASSPORT_ISSUER_PRIVATE_KEY'
    });
  }

  const verifications = await readJsonArray(passportVerificationStorePath);
  const verificationIndex = verifications.findIndex((item) => item.id === verificationId);
  const verification = verifications[verificationIndex];
  if (!verification) {
    return res.status(404).json({ message: 'Passport verification was not found.' });
  }
  if (normalizeAddress(verification.walletAddress).toLowerCase() !== walletAddress.toLowerCase()) {
    return res.status(403).json({ message: 'Verification does not belong to this wallet.' });
  }
  if (verification.status === 'authorized') {
    return res.status(409).json({ message: 'Verification has already been authorized.' });
  }

  let paymentStatus = {
    ok: true,
    status: 'mvp-bypass',
    amount: verification.paidAmount,
    message: 'MVP payment bypass is enabled. Set ATHERA_PASSPORT_REQUIRE_PAYMENT_TX=1 for receipt enforcement.'
  };
  if (paymentTransactionHash || requirePassportPaymentTx) {
    paymentStatus = await verifyRARXPayment({
      transactionHash: paymentTransactionHash,
      walletAddress,
      minimumAmount: verification.paidAmount
    });
    if (!paymentStatus.ok) {
      return res.status(402).json(paymentStatus);
    }
  }

  const deadline = nowUnix() + passportAuthorizationTTLSeconds;
  const digest = passportAuthorizationDigest({
    account: walletAddress,
    proofHash: verification.proofHash,
    nullifierHash: verification.nullifierHash,
    paidAmount: verification.paidAmount,
    paymentReference: verification.paymentReference,
    verificationLevel: verification.verificationLevel,
    expiresAt: verification.expiresAt,
    deadline
  });
  const issuerWallet = new ethers.Wallet(passportIssuerPrivateKey);
  const issuerSignature = await issuerWallet.signMessage(ethers.getBytes(digest));

  const authorization = {
    registryAddress: atheraPassportRegistry,
    account: walletAddress,
    proofHash: verification.proofHash,
    nullifierHash: verification.nullifierHash,
    paidAmount: verification.paidAmount,
    paymentReference: verification.paymentReference,
    verificationLevel: verification.verificationLevel,
    expiresAt: verification.expiresAt,
    deadline,
    authorizationDigest: digest,
    issuer: issuerWallet.address,
    issuerSignature,
    paymentStatus
  };

  verifications[verificationIndex] = {
    ...verification,
    status: 'authorized',
    authorizedAt: new Date().toISOString(),
    authorizationDigest: digest,
    issuer: issuerWallet.address,
    paymentTransactionHash: paymentTransactionHash || null
  };
  await writeJsonArray(passportVerificationStorePath, verifications);

  res.json(authorization);
});

app.get('/api/freelance/milestones', async (req, res) => {
  const wallet = normalizeAddress(req.query.wallet);
  const allMilestones = await readFreelanceMilestones();

  const filtered = isValidEVMAddress(wallet)
    ? allMilestones.filter((item) => {
      return (
        normalizeAddress(item.clientAddress).toLowerCase() === wallet.toLowerCase()
        || normalizeAddress(item.freelancerAddress).toLowerCase() === wallet.toLowerCase()
      );
    })
    : allMilestones;

  filtered.sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
  res.json({ items: filtered.map(serializeMilestone) });
});

app.post('/api/freelance/milestones', async (req, res) => {
  const payload = req.body || {};
  const now = new Date();

  if (!payload.id) {
    return res.status(400).json({ message: 'Milestone id is required.' });
  }
  if (!isValidEVMAddress(payload.clientAddress) || !isValidEVMAddress(payload.freelancerAddress) || !isValidEVMAddress(payload.tokenAddress)) {
    return res.status(400).json({ message: 'Invalid milestone wallet/token address.' });
  }
  if (!allowedFreelanceStatuses.has(payload.status)) {
    return res.status(400).json({ message: 'Invalid milestone status.' });
  }

  const allMilestones = await readFreelanceMilestones();
  const existingIndex = allMilestones.findIndex((item) => item.id === payload.id);
  const baseRecord = existingIndex >= 0 ? allMilestones[existingIndex] : null;

  const normalized = {
    id: String(payload.id),
    clientAddress: normalizeAddress(payload.clientAddress),
    freelancerAddress: normalizeAddress(payload.freelancerAddress),
    tokenAddress: normalizeAddress(payload.tokenAddress),
    amount: String(payload.amount || '0'),
    dueDate: parseDateOrDefault(payload.dueDate, now).toISOString(),
    metadataURI: normalizeRequiredString(payload.metadataURI),
    status: payload.status,
    onchainMilestoneID: normalizeOptionalString(payload.onchainMilestoneID),
    lastTransactionHash: normalizeOptionalString(payload.lastTransactionHash),
    createdAt: parseDateOrDefault(payload.createdAt, now).toISOString(),
    statusUpdatedAt: parseDateOrDefault(payload.statusUpdatedAt, now).toISOString()
  };

  if (baseRecord) {
    normalized.createdAt = parseDateOrDefault(baseRecord.createdAt, now).toISOString();
    allMilestones[existingIndex] = normalized;
  } else {
    allMilestones.push(normalized);
  }

  await writeFreelanceMilestones(allMilestones);
  res.status(baseRecord ? 200 : 201).json(serializeMilestone(normalized));
});

app.patch('/api/freelance/milestones/:id', async (req, res) => {
  const milestoneID = String(req.params.id || '').trim();
  const wallet = normalizeAddress(req.query.wallet);
  const payload = req.body || {};

  if (!milestoneID) {
    return res.status(400).json({ message: 'Milestone id is required.' });
  }
  if (!allowedFreelanceStatuses.has(payload.status)) {
    return res.status(400).json({ message: 'Invalid milestone status.' });
  }

  const allMilestones = await readFreelanceMilestones();
  const index = allMilestones.findIndex((item) => item.id === milestoneID);
  if (index < 0) {
    return res.status(404).json({ message: 'Milestone not found.' });
  }

  const record = allMilestones[index];
  if (!allowedStatusTransitions[record.status]?.has(payload.status)) {
    return res.status(409).json({
      message: `Invalid milestone status transition: ${record.status} -> ${payload.status}.`
    });
  }
  if (isValidEVMAddress(wallet)) {
    const walletLower = wallet.toLowerCase();
    const isOwner = normalizeAddress(record.clientAddress).toLowerCase() === walletLower
      || normalizeAddress(record.freelancerAddress).toLowerCase() === walletLower;
    if (!isOwner) {
      return res.status(403).json({ message: 'Wallet does not have access to this milestone.' });
    }
  }

  record.status = payload.status;
  if (Object.prototype.hasOwnProperty.call(payload, 'lastTransactionHash')) {
    record.lastTransactionHash = normalizeOptionalString(payload.lastTransactionHash);
  }
  if (Object.prototype.hasOwnProperty.call(payload, 'onchainMilestoneID')) {
    record.onchainMilestoneID = normalizeOptionalString(payload.onchainMilestoneID);
  }
  record.statusUpdatedAt = new Date().toISOString();

  allMilestones[index] = record;
  await writeFreelanceMilestones(allMilestones);
  res.json(serializeMilestone(record));
});

app.use((error, _req, res, _next) => {
  console.error('[error]', error);
  res.status(500).json({ message: 'Internal server error.' });
});

app.listen(port, () => {
  console.log(`[backend] listening on http://127.0.0.1:${port}`);
});
