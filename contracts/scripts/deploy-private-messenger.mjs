import { ethers } from "hardhat";
import fs from "node:fs";
import path from "node:path";

const minMessageFee = process.env.ATHERA_MIN_MESSAGE_FEE_WEI || "0";

async function main() {
  const [deployer] = await ethers.getSigners();
  if (!deployer) {
    throw new Error("Missing deployer. Set DEPLOYER_PRIVATE_KEY before deploying.");
  }

  const Messenger = await ethers.getContractFactory("AtheraPrivateMessenger");
  const messenger = await Messenger.deploy(minMessageFee);
  await messenger.waitForDeployment();

  const address = await messenger.getAddress();
  const network = await ethers.provider.getNetwork();
  const deployment = {
    contract: "AtheraPrivateMessenger",
    address,
    chainId: Number(network.chainId),
    minMessageFee,
    deployer: deployer.address,
    deployedAt: new Date().toISOString()
  };

  const outputDir = path.resolve("deployments");
  fs.mkdirSync(outputDir, { recursive: true });
  const outputPath = path.join(outputDir, "AtheraPrivateMessenger.athera.json");
  fs.writeFileSync(outputPath, `${JSON.stringify(deployment, null, 2)}\n`);

  console.log(`AtheraPrivateMessenger deployed to ${address}`);
  console.log(`Deployment saved to ${outputPath}`);
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});
