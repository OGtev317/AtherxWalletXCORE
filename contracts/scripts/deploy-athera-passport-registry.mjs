import fs from 'fs';
import path from 'path';
import { ethers } from 'ethers';

const projectRoot = process.cwd();
const rpcUrl =
  process.env.ATHERA_RPC_URL ||
  'http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const chainId = 1517;

const rARXToken = process.env.RARX_TOKEN || '0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c';
const treasury = process.env.PASSPORT_TREASURY || '0x141a593945004640Fe19857C455d3E7A393a1835';

function feeFromEnv(name) {
  return ethers.parseUnits(process.env[name] || '0', 18);
}

function paymentModeFromEnv() {
  const raw = (process.env.PASSPORT_PAYMENT_MODE || 'authorized').toLowerCase();
  if (raw === 'direct' || raw === 'directerc20' || raw === '0') return 0;
  if (raw === 'authorized' || raw === 'authorizedissuer' || raw === '1') return 1;
  throw new Error(`Invalid PASSPORT_PAYMENT_MODE: ${process.env.PASSPORT_PAYMENT_MODE}`);
}

function readArtifact() {
  const artifactPath = path.join(
    projectRoot,
    'artifacts',
    'src',
    'AtheraPassportRegistry.sol',
    'AtheraPassportRegistry.json'
  );
  return JSON.parse(fs.readFileSync(artifactPath, 'utf8'));
}

const privateKey = process.env.DEPLOYER_PRIVATE_KEY;
if (!privateKey) throw new Error('DEPLOYER_PRIVATE_KEY is missing');

const provider = new ethers.JsonRpcProvider(rpcUrl, chainId);
const network = await provider.getNetwork();
if (Number(network.chainId) !== chainId) {
  throw new Error(`Wrong chain ID: expected ${chainId}, got ${network.chainId}`);
}

const wallet = new ethers.Wallet(privateKey, provider);
const balance = await provider.getBalance(wallet.address);

const passportCreationFee = feeFromEnv('PASSPORT_CREATION_FEE_RARX');
const verificationTierFee = feeFromEnv('PASSPORT_VERIFICATION_TIER_FEE_RARX');
const avatarUpdateFee = feeFromEnv('PASSPORT_AVATAR_UPDATE_FEE_RARX');
const paymentMode = paymentModeFromEnv();
const deployOverrides = {};
if (process.env.DEPLOY_MAX_FEE_GWEI) {
  deployOverrides.maxFeePerGas = ethers.parseUnits(process.env.DEPLOY_MAX_FEE_GWEI, 'gwei');
  deployOverrides.maxPriorityFeePerGas = ethers.parseUnits(
    process.env.DEPLOY_PRIORITY_FEE_GWEI || '1',
    'gwei'
  );
}

console.log('Deployer:', wallet.address);
console.log('Balance:', ethers.formatEther(balance), 'WAAX');
console.log('rARX token/reference:', rARXToken);
console.log('Treasury:', treasury);
console.log('Passport creation fee:', ethers.formatUnits(passportCreationFee, 18), 'rARX');
console.log('Verification tier fee:', ethers.formatUnits(verificationTierFee, 18), 'rARX');
console.log('Avatar update fee:', ethers.formatUnits(avatarUpdateFee, 18), 'rARX');
console.log('Payment mode:', paymentMode === 0 ? 'DirectERC20' : 'AuthorizedIssuer');
if (deployOverrides.maxFeePerGas) {
  console.log('Deploy max fee:', ethers.formatUnits(deployOverrides.maxFeePerGas, 'gwei'), 'gwei');
  console.log(
    'Deploy priority fee:',
    ethers.formatUnits(deployOverrides.maxPriorityFeePerGas, 'gwei'),
    'gwei'
  );
}

const artifact = readArtifact();
const factory = new ethers.ContractFactory(artifact.abi, artifact.bytecode, wallet);
const deployed = await factory.deploy(
  rARXToken,
  treasury,
  passportCreationFee,
  verificationTierFee,
  avatarUpdateFee,
  paymentMode,
  deployOverrides
);

const deploymentTx = deployed.deploymentTransaction();
console.log('Deployment tx:', deploymentTx?.hash ?? 'unknown');

await deployed.waitForDeployment();
const address = await deployed.getAddress();
console.log('AtheraPassportRegistry deployed to:', address);

const outDir = path.join(projectRoot, 'deployments');
fs.mkdirSync(outDir, { recursive: true });

const outFile = path.join(outDir, 'AtheraPassportRegistry.athera.json');
fs.writeFileSync(
  outFile,
  JSON.stringify(
    {
      contractName: 'AtheraPassportRegistry',
      address,
      deploymentTxHash: deploymentTx?.hash ?? null,
      chainId,
      constructorArgs: {
        rARXToken,
        treasury,
        passportCreationFee: passportCreationFee.toString(),
        verificationTierFee: verificationTierFee.toString(),
        avatarUpdateFee: avatarUpdateFee.toString(),
        paymentMode,
      },
      abi: artifact.abi,
    },
    null,
    2
  )
);
console.log('Saved deployment artifact:', outFile);
