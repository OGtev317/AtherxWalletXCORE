import fs from 'fs';
import path from 'path';
import { ethers } from 'ethers';

const projectRoot = process.cwd();
const rpcUrl =
  process.env.ATHERA_RPC_URL ||
  'http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const chainId = 1517;

function readJson(filePath) {
  return JSON.parse(fs.readFileSync(filePath, 'utf8'));
}

function readArtifact() {
  const artifactPath = path.join(
    projectRoot,
    'artifacts',
    'src',
    'AtheraPhysicalCardRegistry.sol',
    'AtheraPhysicalCardRegistry.json'
  );
  return readJson(artifactPath);
}

const privateKey = process.env.DEPLOYER_PRIVATE_KEY;
if (!/^0x[a-fA-F0-9]{64}$/.test((privateKey || '').trim())) {
  throw new Error('DEPLOYER_PRIVATE_KEY must be set to a 0x-prefixed private key.');
}

const passportDeploymentPath = path.join(
  projectRoot,
  'deployments',
  'AtheraPassportRegistry.athera.json'
);
const passportDeployment = readJson(passportDeploymentPath);
const passportRegistry = process.env.ATHERA_PASSPORT_REGISTRY || passportDeployment.address;

if (!ethers.isAddress(passportRegistry)) {
  throw new Error(`Invalid Athera Passport registry address: ${passportRegistry}`);
}

const provider = new ethers.JsonRpcProvider(rpcUrl, chainId);
const network = await provider.getNetwork();
if (Number(network.chainId) !== chainId) {
  throw new Error(`Wrong chain ID: expected ${chainId}, got ${network.chainId}`);
}

const wallet = new ethers.Wallet(privateKey.trim(), provider);
const balance = await provider.getBalance(wallet.address);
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
console.log('Passport registry:', passportRegistry);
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
const deployed = await factory.deploy(passportRegistry, deployOverrides);

const deploymentTx = deployed.deploymentTransaction();
console.log('Deployment tx:', deploymentTx?.hash ?? 'unknown');

await deployed.waitForDeployment();
const address = await deployed.getAddress();
console.log('AtheraPhysicalCardRegistry deployed to:', address);

const outDir = path.join(projectRoot, 'deployments');
fs.mkdirSync(outDir, { recursive: true });

const outFile = path.join(outDir, 'AtheraPhysicalCardRegistry.athera.json');
fs.writeFileSync(
  outFile,
  JSON.stringify(
    {
      contractName: 'AtheraPhysicalCardRegistry',
      address,
      deploymentTxHash: deploymentTx?.hash ?? null,
      chainId,
      constructorArgs: {
        passportRegistry,
      },
      abi: artifact.abi,
    },
    null,
    2
  )
);
console.log('Saved deployment artifact:', outFile);
