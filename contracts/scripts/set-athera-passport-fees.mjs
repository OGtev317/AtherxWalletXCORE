import fs from 'fs';
import { ethers } from 'ethers';

const rpcUrl =
  process.env.ATHERA_RPC_URL ||
  'http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const chainId = 1517;
const deploymentPath = './deployments/AtheraPassportRegistry.athera.json';

const rawPrivateKey = process.env.OWNER_PRIVATE_KEY || process.env.DEPLOYER_PRIVATE_KEY;
if (!rawPrivateKey) throw new Error('OWNER_PRIVATE_KEY or DEPLOYER_PRIVATE_KEY is missing');

function normalizePrivateKey(value) {
  const trimmed = value.trim();
  if (/^[0-9a-fA-F]{64}$/.test(trimmed)) return `0x${trimmed}`;
  if (/^0x[0-9a-fA-F]{64}$/.test(trimmed)) return trimmed;
  throw new Error(
    'Owner key must be a 64-character hex private key, with or without 0x. Export with: platform keys export --name <key> --format hex --output-file <file>'
  );
}

const privateKey = normalizePrivateKey(rawPrivateKey);

function fee(name, fallback) {
  return ethers.parseUnits(process.env[name] || fallback, 18);
}

const passportCreationFee = fee('PASSPORT_CREATION_FEE_RARX', '143');
const verificationTierFee = fee('PASSPORT_VERIFICATION_TIER_FEE_RARX', '215');
const avatarUpdateFee = fee('PASSPORT_AVATAR_UPDATE_FEE_RARX', '143');

const provider = new ethers.JsonRpcProvider(rpcUrl, chainId);
const wallet = new ethers.Wallet(privateKey, provider);
const deployment = JSON.parse(fs.readFileSync(deploymentPath, 'utf8'));
const contract = new ethers.Contract(deployment.address, deployment.abi, wallet);

const network = await provider.getNetwork();
if (Number(network.chainId) !== chainId) {
  throw new Error(`Wrong chain ID: expected ${chainId}, got ${network.chainId}`);
}

const owner = await contract.owner();
if (owner.toLowerCase() !== wallet.address.toLowerCase()) {
  throw new Error(`Signer is not contract owner. signer=${wallet.address} owner=${owner}`);
}

const overrides = {};
if (process.env.TX_MAX_FEE_GWEI) {
  overrides.maxFeePerGas = ethers.parseUnits(process.env.TX_MAX_FEE_GWEI, 'gwei');
  overrides.maxPriorityFeePerGas = ethers.parseUnits(process.env.TX_PRIORITY_FEE_GWEI || '1', 'gwei');
}

console.log('Registry:', deployment.address);
console.log('Owner signer:', wallet.address);
console.log('Passport creation fee:', ethers.formatUnits(passportCreationFee, 18), 'rARX');
console.log('Verification tier fee:', ethers.formatUnits(verificationTierFee, 18), 'rARX');
console.log('Avatar update fee:', ethers.formatUnits(avatarUpdateFee, 18), 'rARX');

async function send(label, txPromise) {
  const tx = await txPromise;
  console.log(`${label} tx:`, tx.hash);
  const receipt = await tx.wait();
  console.log(`${label} status:`, receipt.status, 'block:', receipt.blockNumber);
}

await send('setPassportCreationFee', contract.setPassportCreationFee(passportCreationFee, overrides));
await send('setVerificationTierFee', contract.setVerificationTierFee(verificationTierFee, overrides));
await send('setAvatarUpdateFee', contract.setAvatarUpdateFee(avatarUpdateFee, overrides));

const [creation, verification, avatar, required] = await Promise.all([
  contract.passportCreationFee(),
  contract.verificationTierFee(),
  contract.avatarUpdateFee(),
  contract.requiredPassportFee(),
]);

console.log('Confirmed passportCreationFee:', ethers.formatUnits(creation, 18), 'rARX');
console.log('Confirmed verificationTierFee:', ethers.formatUnits(verification, 18), 'rARX');
console.log('Confirmed avatarUpdateFee:', ethers.formatUnits(avatar, 18), 'rARX');
console.log('Confirmed requiredPassportFee:', ethers.formatUnits(required, 18), 'rARX');
