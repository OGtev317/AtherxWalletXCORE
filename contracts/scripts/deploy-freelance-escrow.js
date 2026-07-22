import hre from 'hardhat';

async function main() {
  const [deployer] = await hre.ethers.getSigners();
  if (!deployer) throw new Error('No deployer signer configured');

  const balance = await hre.ethers.provider.getBalance(deployer.address);
  console.log('Deployer:', deployer.address);
  console.log('Balance:', hre.ethers.formatEther(balance), 'WAAX');

  const Factory = await hre.ethers.getContractFactory('FreelanceEscrow');
  const contract = await Factory.deploy();
  await contract.waitForDeployment();
  const address = await contract.getAddress();

  const deploymentTx = contract.deploymentTransaction();
  console.log('FreelanceEscrow deployed to:', address);
  console.log('Deployment tx:', deploymentTx?.hash || 'unknown');
}

main().catch((e) => {
  console.error(e);
  process.exitCode = 1;
});
