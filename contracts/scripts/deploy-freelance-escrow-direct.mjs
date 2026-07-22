import fs from 'fs';
import path from 'path';
import solc from 'solc';
import { ethers } from 'ethers';

const projectRoot = process.cwd();
const sourcePath = path.join(projectRoot, 'src', 'FreelanceEscrow.sol');
const source = fs.readFileSync(sourcePath, 'utf8');

function findImports(importPath) {
  const candidates = [
    path.join(projectRoot, importPath),
    path.join(projectRoot, 'node_modules', importPath),
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) {
      return { contents: fs.readFileSync(p, 'utf8') };
    }
  }
  return { error: `File not found: ${importPath}` };
}

const input = {
  language: 'Solidity',
  sources: {
    'FreelanceEscrow.sol': { content: source },
  },
  settings: {
    optimizer: { enabled: true, runs: 200 },
    outputSelection: {
      '*': {
        '*': ['abi', 'evm.bytecode.object'],
      },
    },
  },
};

const output = JSON.parse(solc.compile(JSON.stringify(input), { import: findImports }));
if (output.errors) {
  const fatal = output.errors.filter((e) => e.severity === 'error');
  output.errors.forEach((e) => console.log(e.formattedMessage));
  if (fatal.length) process.exit(1);
}

const contract = output.contracts['FreelanceEscrow.sol']['FreelanceEscrow'];
const abi = contract.abi;
const bytecode = '0x' + contract.evm.bytecode.object;

const pk = process.env.DEPLOYER_PRIVATE_KEY;
if (!pk) throw new Error('DEPLOYER_PRIVATE_KEY is missing');

const rpcUrl = 'http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const provider = new ethers.JsonRpcProvider(rpcUrl, 1517);
const wallet = new ethers.Wallet(pk, provider);

const balance = await provider.getBalance(wallet.address);
console.log('Deployer:', wallet.address);
console.log('Balance:', ethers.formatEther(balance), 'WAAX');

const factory = new ethers.ContractFactory(abi, bytecode, wallet);
const deployed = await factory.deploy();
console.log('Deployment tx:', deployed.deploymentTransaction()?.hash ?? 'unknown');
await deployed.waitForDeployment();
const addr = await deployed.getAddress();
console.log('FreelanceEscrow deployed to:', addr);

// persist deployment artifact
const outDir = path.join(projectRoot, 'deployments');
fs.mkdirSync(outDir, { recursive: true });
const outFile = path.join(outDir, 'FreelanceEscrow.athera.json');
fs.writeFileSync(outFile, JSON.stringify({
  contractName: 'FreelanceEscrow',
  address: addr,
  deploymentTxHash: deployed.deploymentTransaction()?.hash ?? null,
  chainId: 1517,
  abi,
}, null, 2));
console.log('Saved deployment artifact:', outFile);
