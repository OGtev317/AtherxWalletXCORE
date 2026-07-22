import fs from 'node:fs';
import { ethers } from 'ethers';

const deploymentPath = './deployments/AtheraPassportRegistry.athera.json';
const deployment = JSON.parse(fs.readFileSync(deploymentPath, 'utf8'));

const rpcUrl = process.env.ATHERA_RPC_URL
  || 'https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const ownerPrivateKey = process.env.OWNER_PRIVATE_KEY || process.env.DEPLOYER_PRIVATE_KEY || '';
const issuerAddress = process.env.PASSPORT_ISSUER_ADDRESS || '';
const active = process.env.PASSPORT_ISSUER_ACTIVE !== '0';

if (!/^0x[a-fA-F0-9]{64}$/.test(ownerPrivateKey.trim())) {
  throw new Error('OWNER_PRIVATE_KEY must be set to the current Passport registry owner private key.');
}
if (!ethers.isAddress(issuerAddress)) {
  throw new Error('PASSPORT_ISSUER_ADDRESS must be set to the issuer wallet address.');
}

const provider = new ethers.JsonRpcProvider(rpcUrl, {
  chainId: deployment.chainId,
  name: 'athera'
});
const signer = new ethers.Wallet(ownerPrivateKey, provider);
const registry = new ethers.Contract(
  deployment.address,
  [
    'function owner() view returns (address)',
    'function issuers(address) view returns (bool)',
    'function setIssuer(address issuer, bool active)'
  ],
  signer
);

const owner = await registry.owner();
if (owner.toLowerCase() !== signer.address.toLowerCase()) {
  throw new Error(`Signer is not contract owner. signer=${signer.address} owner=${owner}`);
}

const before = await registry.issuers(issuerAddress);
if (before === active) {
  console.log(`Issuer already ${active ? 'active' : 'inactive'}: ${issuerAddress}`);
  process.exit(0);
}

const tx = await registry.setIssuer(issuerAddress, active);
console.log('setIssuer tx:', tx.hash);
const receipt = await tx.wait();
console.log('confirmed block:', receipt.blockNumber);
console.log('issuer:', issuerAddress);
console.log('active:', active);
