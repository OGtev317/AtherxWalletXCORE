import { HDNodeWallet, Mnemonic } from "ethers";

const TARGET = (process.env.TARGET_OWNER || "0x141a593945004640Fe19857C455d3E7A393a1835").toLowerCase();
const MNEMONIC = process.env.MNEMONIC?.trim();
const MAX_INDEX = Number(process.env.MAX_INDEX || 200);

if (!MNEMONIC) {
  console.error("Missing MNEMONIC env var.");
  process.exit(1);
}

let phrase;
try {
  phrase = Mnemonic.fromPhrase(MNEMONIC).phrase;
} catch {
  console.error("Invalid mnemonic phrase.");
  process.exit(1);
}

const paths = [
  "m/44'/60'/0'/0",   // MetaMask/Rabby default EVM
  "m/44'/60'/0'/1",   // alternate change chain
  "m/44'/60'/0'",     // some wallets
  "m/44'/9000'/0'/0", // wallet-specific customs (rare)
  "m/44'/9000'/0'",   // wallet-specific customs (rare)
];

let found = false;
for (const base of paths) {
  for (let i = 0; i <= MAX_INDEX; i++) {
    const path = `${base}/${i}`;
    let wallet;
    try {
      wallet = HDNodeWallet.fromPhrase(phrase, undefined, path);
    } catch {
      continue;
    }
    if (wallet.address.toLowerCase() === TARGET) {
      console.log("MATCH_FOUND");
      console.log(`address=${wallet.address}`);
      console.log(`path=${path}`);
      found = true;
      break;
    }
  }
  if (found) break;
}

if (!found) {
  console.log("NO_MATCH");
  console.log(`searched_paths=${paths.join(",")}`);
  console.log(`max_index=${MAX_INDEX}`);
}
