import { createPublicClient, getAddress, http, parseAbi, type Address } from "viem";

const ATHERA_CHAIN_ID = 1517;
const ATHERA_RPC_URL =
  "https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc";

const atheraViemChain = {
  id: ATHERA_CHAIN_ID,
  name: "Athera",
  nativeCurrency: {
    name: "Wrapped Athera",
    symbol: "WAAX",
    decimals: 18,
  },
  rpcUrls: {
    default: { http: [ATHERA_RPC_URL] },
    public: { http: [ATHERA_RPC_URL] },
  },
} as const;

export const encryptedERCAddress = getAddress("0x76427a31a909479c04a167dcfc8c45ad7587fcc7");
export const registrarAddress = getAddress("0xfe05dba857af7941d6010b726e1b8b2549adc611");
export const babyJubJubLibraryAddress = getAddress("0xea11917755cd77ee9f1e3726cc209b716924be9a");

const registrarAbi = parseAbi([
  "function getUserPublicKey(address user) view returns (uint256[2])",
  "function isUserRegistered(address user) view returns (bool)",
  "function userPublicKeys(address user) view returns (uint256 x, uint256 y)",
]);

const atheraPublicClient = createPublicClient({
  chain: atheraViemChain,
  transport: http(ATHERA_RPC_URL),
});

export function assertAtheraChainId(chainId: number) {
  if (chainId !== ATHERA_CHAIN_ID) {
    throw new Error(
      `Encrypted registry contracts are pinned to Athera (chainId ${ATHERA_CHAIN_ID}). Received chainId ${chainId}.`,
    );
  }
}

async function assertContractCode(address: Address, label: string) {
  const code = await atheraPublicClient.getBytecode({ address });
  if (!code || code === "0x") {
    throw new Error(
      `${label} is not deployed on Athera at ${address}. Verify address, chain RPC, or deployment.`,
    );
  }
}

export async function assertEncryptedContractsReady() {
  await Promise.all([
    assertContractCode(registrarAddress, "Registrar"),
    assertContractCode(babyJubJubLibraryAddress, "BabyJubJub library"),
    assertContractCode(encryptedERCAddress, "EncryptedERC"),
  ]);
}

export async function isUserRegistered(userAddress: Address) {
  await assertContractCode(registrarAddress, "Registrar");
  return atheraPublicClient.readContract({
    address: registrarAddress,
    abi: registrarAbi,
    functionName: "isUserRegistered",
    args: [getAddress(userAddress)],
  });
}

export async function getUserPublicKey(userAddress: Address) {
  await assertContractCode(registrarAddress, "Registrar");
  const [x, y] = await atheraPublicClient.readContract({
    address: registrarAddress,
    abi: registrarAbi,
    functionName: "getUserPublicKey",
    args: [getAddress(userAddress)],
  });
  return { x, y } as const;
}

export async function getRegisteredUserPublicKey(userAddress: Address) {
  const checksumUser = getAddress(userAddress);
  const registered = await isUserRegistered(checksumUser);
  if (!registered) {
    throw new Error(`User ${checksumUser} is not registered in registrar ${registrarAddress}.`);
  }
  return getUserPublicKey(checksumUser);
}

