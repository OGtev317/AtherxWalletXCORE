import {
  createThirdwebClient,
  getContract,
  prepareContractCall,
  prepareTransaction,
  toUnits,
  toWei,
} from "thirdweb";
import { defineChain } from "thirdweb/chains";

export const ATHERA_THIRDWEB_CLIENT_ID =
  process.env.EXPO_PUBLIC_THIRDWEB_CLIENT_ID ?? "c8d62e4ec55216d4169ad674fdfc7847";

export const atheraChain = defineChain({
  id: 1517,
  name: "Athera",
  nativeCurrency: {
    name: "Wrapped Athera",
    symbol: "WAAX",
    decimals: 18,
  },
  rpc: "https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc",
});

export const thirdwebClient = createThirdwebClient({
  clientId: ATHERA_THIRDWEB_CLIENT_ID,
});

export const arxContractAddress = "0xb1435740f3dF05E09E696013CD7e4510e2462b92" as const;

export const arxContract = getContract({
  client: thirdwebClient,
  chain: atheraChain,
  address: arxContractAddress,
});

export const arxTokenProviderConfig = {
  address: arxContractAddress,
  client: thirdwebClient,
  chain: atheraChain,
};

export const arxSaleWallet = "0x141a593945004640Fe19857C455d3E7A393a1835";
export const marketplaceEscrowWallet = "0x141a593945004640Fe19857C455d3E7A393a1835";
export const marketplacePostUploadFeeWAAX = "0.01";

export function prepareARXMarketplacePayment(params: {
  payoutWallet: string;
  arxAmount: string;
}) {
  return prepareContractCall({
    contract: arxContract,
    method: "function transfer(address to, uint256 amount) returns (bool)",
    params: [params.payoutWallet, toUnits(params.arxAmount, 18)],
  });
}

export function prepareARXPurchase(params: {
  waaxAmount: string;
}) {
  return prepareTransaction({
    client: thirdwebClient,
    chain: atheraChain,
    to: arxSaleWallet,
    value: toWei(params.waaxAmount),
  });
}

export function prepareMarketplacePostUploadFee() {
  return prepareTransaction({
    client: thirdwebClient,
    chain: atheraChain,
    to: marketplaceEscrowWallet,
    value: toWei(marketplacePostUploadFeeWAAX),
  });
}
