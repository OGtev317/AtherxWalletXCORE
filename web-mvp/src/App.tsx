import React, { useEffect, useMemo, useState } from "react";
import { createRoot } from "react-dom/client";
import {
  Activity,
  BadgeCheck,
  ChevronDown,
  Clipboard,
  Copy,
  CreditCard,
  ExternalLink,
  Fingerprint,
  IdCard,
  Loader2,
  Network,
  PlusCircle,
  QrCode,
  RefreshCcw,
  Send,
  SendHorizontal,
  ShieldCheck,
  UserRoundPlus,
  Wallet
} from "lucide-react";
import "./main.css";
import passportCard from "./assets/atherapassport-1.png";
import atheraCoreLogo from "./assets/athera-core-logo.png";
import atheraPassportLogo from "./assets/athera-passport-logo.png";
import arxLogo from "./assets/arx-wallet-logo-transparent.png";
import avaxLogo from "./assets/avax-wallet-logo.png";
import rarxLogo from "./assets/rarx-wallet-logo-transparent.png";
import waaxLogo from "./assets/waax-wallet-logo.png";

const API_BASE = import.meta.env.VITE_ATHERA_PASSPORT_API ?? "http://127.0.0.1:8787";
const FIRST_WALLET = "0x7a595334e59f7E5D703550210cb55c1d4448C57F";
const ATHERA_RPC_URL = "https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc";
const AVALANCHE_RPC_URL = "https://api.avax.network/ext/bc/C/rpc";
const ARX_CONTRACT = "0xb1435740f3dF05E09E696013CD7e4510e2462b92";
const RARX_CONTRACT = "0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c";
const RARX_BUY_URL = "https://thirdweb.com/avalanche/0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c";

type Tab = "wallet" | "apply" | "card";
type TokenSymbol = "WAAX" | "ARX" | "rARX" | "AVAX";

type PassportConfig = {
  chainId: number;
  registryAddress: string;
  rARXToken: string;
  treasury: string;
  requiredFeeRARX: string;
  paymentMode: string;
  requirePaymentTx: boolean;
  hasIssuerKey: boolean;
};

type PassportSecurity = {
  ok: boolean;
  chainId: number;
  registry: string;
  walletAddress: string;
  passport: {
    found: boolean;
    passportId: string;
    wallet: string;
    proofHash: string;
    valid: boolean;
    status: string;
    issuer: string;
    verificationLevel: number;
    nullifierHash: string;
    createdAt: string;
    updatedAt: string;
    expiresAt: string;
    avatarKind: string;
    avatarURI: string;
  };
  access: {
    allowProtectedAction: boolean;
    reason: string;
  };
  checkedAt: string;
};

type Challenge = {
  id: string;
  walletAddress: string;
  promptTitle: string;
  promptInstruction: string;
  nonce: string;
  expiresAt: string;
  status: string;
};

type Verification = {
  id: string;
  walletAddress: string;
  challengeId: string;
  selfieHash: string;
  proofHash: string;
  nullifierHash: string;
  paidAmount: string;
  requiredFeeRARX: string;
  verificationLevel: number;
  expiresAt: number;
  status: string;
};

type Authorization = {
  registryAddress: string;
  account: string;
  authorizationDigest: string;
  issuer: string;
  issuerSignature: string;
  paymentStatus: {
    ok: boolean;
    status: string;
    message?: string;
  };
};

type LiveStatus = {
  ok?: boolean;
  status?: string;
  blockNumber?: number | string;
  latestBlock?: number | string;
  blockHex?: string;
  chainId?: number | string;
  chainHex?: string;
  updatedAt?: string;
  error?: string;
};

type WalletToken = {
  symbol: TokenSymbol;
  name: string;
  balance: string;
  valueText: string;
  tokenAddress: string;
  networkLabel: string;
  helperText: string;
  defaultAmount: string;
  isNative: boolean;
  logo: string;
  accent: string;
};

type SendPreview = {
  asset: TokenSymbol;
  recipient: string;
  amount: string;
  network: string;
  helperText: string;
};

const WALLET_TOKENS: WalletToken[] = [
  {
    symbol: "WAAX",
    name: "Wrapped Athera",
    balance: "Loading",
    valueText: "Chain 1517",
    tokenAddress: "Native coin",
    networkLabel: "Athera chain 1517",
    helperText: "Send WAAX on Athera. WAAX also covers gas on Athera.",
    defaultAmount: "0.1",
    isNative: true,
    logo: waaxLogo,
    accent: "#19bff5"
  },
  {
    symbol: "ARX",
    name: "AtheraX",
    balance: "Loading",
    valueText: `Contract ${ARX_CONTRACT}`,
    tokenAddress: ARX_CONTRACT,
    networkLabel: "Athera chain 1517",
    helperText: "Send ARX ERC-20 on Athera. WAAX covers gas.",
    defaultAmount: "25",
    isNative: false,
    logo: arxLogo,
    accent: "#ff3a3a"
  },
  {
    symbol: "rARX",
    name: "Reward ARX",
    balance: "Loading",
    valueText: `Contract ${RARX_CONTRACT}`,
    tokenAddress: RARX_CONTRACT,
    networkLabel: "Avalanche C-Chain 43114",
    helperText: "Send rARX ERC-20 on Avalanche C-Chain. AVAX covers gas.",
    defaultAmount: "25",
    isNative: false,
    logo: rarxLogo,
    accent: "#f5b84f"
  },
  {
    symbol: "AVAX",
    name: "Avalanche",
    balance: "Loading",
    valueText: "Chain 43114",
    tokenAddress: "Native coin",
    networkLabel: "Avalanche C-Chain 43114",
    helperText: "Send native AVAX on Avalanche C-Chain.",
    defaultAmount: "0.1",
    isNative: true,
    logo: avaxLogo,
    accent: "#7ddb53"
  }
];

function shortAddress(value: string) {
  if (!value || value.length < 13) return value || "Not connected";
  return `${value.slice(0, 6)}...${value.slice(-5)}`;
}

function compactHash(value: string) {
  if (!value || value.length < 18) return value || "Not generated";
  return `${value.slice(0, 10)}...${value.slice(-8)}`;
}

function formatLiveBlock(liveStatus: LiveStatus | null) {
  const blockValue = liveStatus?.blockNumber ?? liveStatus?.latestBlock;
  if (blockValue !== undefined && blockValue !== null && `${blockValue}` !== "") return `${blockValue}`;
  if (liveStatus?.blockHex) return `${Number.parseInt(liveStatus.blockHex, 16)}`;
  return "Not loaded";
}

function formatLiveChainId(liveStatus: LiveStatus | null, config: PassportConfig | null) {
  const chainValue = liveStatus?.chainId ?? config?.chainId;
  if (chainValue !== undefined && chainValue !== null && `${chainValue}` !== "") return `${chainValue}`;
  if (liveStatus?.chainHex) return `${Number.parseInt(liveStatus.chainHex, 16)}`;
  return "1517";
}

function displayTokenBalance(token: WalletToken) {
  return token.balance === "Loading" ? `Not loaded ${token.symbol}` : `${token.balance} ${token.symbol}`;
}

async function apiGet<T>(path: string): Promise<T> {
  const response = await fetch(`${API_BASE}${path}`);
  if (!response.ok) throw new Error(`GET ${path} failed: ${response.status}`);
  return response.json();
}

async function apiPost<T>(path: string, body: unknown): Promise<T> {
  const response = await fetch(`${API_BASE}${path}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body)
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(payload.message ?? `POST ${path} failed: ${response.status}`);
  }
  return payload;
}

async function makeProofHash(walletAddress: string, challengeId: string) {
  const bytes = new TextEncoder().encode(`athera-web-mvp:${walletAddress}:${challengeId}:${Date.now()}`);
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return `0x${Array.from(new Uint8Array(digest)).map((byte) => byte.toString(16).padStart(2, "0")).join("")}`;
}

function App() {
  const [activeTab, setActiveTab] = useState<Tab>("wallet");
  const [walletAddress, setWalletAddress] = useState(FIRST_WALLET);
  const [config, setConfig] = useState<PassportConfig | null>(null);
  const [security, setSecurity] = useState<PassportSecurity | null>(null);
  const [liveStatus, setLiveStatus] = useState<LiveStatus | null>(null);
  const [challenge, setChallenge] = useState<Challenge | null>(null);
  const [verification, setVerification] = useState<Verification | null>(null);
  const [authorization, setAuthorization] = useState<Authorization | null>(null);
  const [selfieHash, setSelfieHash] = useState("");
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState("");

  const passport = security?.passport;
  const statusLabel = passport?.valid ? "Verified" : passport?.found ? passport.status : "Unverified";

  const steps = useMemo(
    () => [
      { title: "Wallet", value: walletAddress ? "Linked" : "Missing", complete: Boolean(walletAddress) },
      { title: "Challenge", value: challenge ? "Ready" : "Open", complete: Boolean(challenge) },
      { title: "Selfie Proof", value: selfieHash ? "Generated" : "Needed", complete: Boolean(selfieHash) },
      { title: "Authorization", value: authorization ? "Signed" : "Pending", complete: Boolean(authorization) }
    ],
    [authorization, challenge, selfieHash, walletAddress]
  );

  useEffect(() => {
    void refreshAll();
  }, []);

  async function refreshAll() {
    setBusy(true);
    setMessage("");
    try {
      const [nextConfig, nextSecurity, nextLiveStatus] = await Promise.all([
        apiGet<PassportConfig>("/api/passport/config"),
        apiGet<PassportSecurity>(`/api/passport/security?walletAddress=${encodeURIComponent(walletAddress)}`),
        apiGet<LiveStatus>("/api/athera-live").catch((error) => ({
          ok: false,
          status: error instanceof Error ? error.message : "Live feed unavailable"
        }))
      ]);
      setConfig(nextConfig);
      setSecurity(nextSecurity);
      setLiveStatus(nextLiveStatus);
      setMessage(nextSecurity.access.reason);
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to refresh Passport state.");
    } finally {
      setBusy(false);
    }
  }

  async function requestChallenge() {
    setBusy(true);
    setMessage("");
    try {
      const nextChallenge = await apiPost<Challenge>("/api/passport/challenge", { walletAddress });
      setChallenge(nextChallenge);
      setMessage(nextChallenge.promptInstruction);
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to request challenge.");
    } finally {
      setBusy(false);
    }
  }

  async function generateSelfieProof() {
    if (!challenge) {
      setMessage("Request a liveness challenge first.");
      return;
    }
    const hash = await makeProofHash(walletAddress, challenge.id);
    setSelfieHash(hash);
    setMessage("Local browser proof hash generated. No raw selfie media is stored in this MVP.");
  }

  async function verifyLiveness() {
    if (!challenge || !selfieHash) {
      setMessage("Challenge and selfie proof are required before verification.");
      return;
    }
    setBusy(true);
    setMessage("");
    try {
      const nextVerification = await apiPost<Verification>("/api/passport/verify", {
        walletAddress,
        challengeId: challenge.id,
        selfieHash,
        livenessCompleted: true
      });
      setVerification(nextVerification);
      setMessage("Verification record created. Mint authorization can be requested.");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to verify liveness.");
    } finally {
      setBusy(false);
    }
  }

  async function authorizeMint() {
    if (!verification) {
      setMessage("Create a verification record first.");
      return;
    }
    setBusy(true);
    setMessage("");
    try {
      const nextAuthorization = await apiPost<Authorization>("/api/passport/authorize", {
        walletAddress,
        verificationId: verification.id
      });
      setAuthorization(nextAuthorization);
      setMessage("Issuer authorization is ready. Browser transaction signing is the next build step.");
    } catch (error) {
      setMessage(error instanceof Error ? error.message : "Unable to authorize mint.");
    } finally {
      setBusy(false);
    }
  }

  const tabs: Array<{ id: Tab; label: string; icon: React.ReactNode }> = [
    { id: "wallet", label: "Wallet", icon: <Wallet size={20} /> },
    { id: "apply", label: "Apply", icon: <UserRoundPlus size={20} /> },
    { id: "card", label: "Passport Card", icon: <IdCard size={20} /> }
  ];

  return (
    <main className="app-shell">
      <section className="hero">
        <div className="hero-copy">
          <p className="eyebrow">AtheraVerse Wallet</p>
          <div className="hero-title-row">
            <div className="brand-mark">
              <img src={atheraCoreLogo} alt="Athera Core" />
            </div>
            <h1>Athera Wallet Web MVP</h1>
          </div>
          <p className="lede">
            The browser build of the Athera wallet simulator, aligned with the AtheraVerse orbit console for
            Avalanche reviewers.
          </p>
          <div className="cta-row">
            <span className="status-pill">
              <ShieldCheck size={18} />
              {statusLabel}
            </span>
            <span className="status-pill live">
              <Activity size={18} />
              Block {formatLiveBlock(liveStatus)}
            </span>
          </div>
          <ul className="chips" aria-label="Wallet highlights">
            <li>ARX wallet surface</li>
            <li>WAAX gas rail</li>
            <li>rARX rewards path</li>
            <li>Athera Passport ID</li>
          </ul>
        </div>

        <aside className="orbit-console" aria-label="Athera wallet orbit map">
          <div className="space-grid" />
          <div className="orbit-ring orbit-ring-one" />
          <div className="orbit-ring orbit-ring-two" />
          <div className="orbit-ring orbit-ring-three" />
          <div className="core-planet">
            <img src={atheraCoreLogo} alt="" />
            <span>Athera</span>
            <strong>Core</strong>
          </div>
          <div className="orbit-token orbit-token-waax">
            <TokenLogo token={WALLET_TOKENS[0]} />
            <span>WAAX</span>
          </div>
          <div className="orbit-token orbit-token-arx">
            <TokenLogo token={WALLET_TOKENS[1]} />
            <span>ARX</span>
          </div>
          <div className="orbit-token orbit-token-rarx">
            <TokenLogo token={WALLET_TOKENS[2]} />
            <span>rARX</span>
          </div>
          <div className="orbit-token orbit-token-passport">
            <img src={atheraPassportLogo} alt="" />
            <span>Passport</span>
          </div>
          <div className="signal-card">
            <p>Flight deck</p>
            <strong>{security?.access.reason ?? "Wallet status loading"}</strong>
            <div className="signal-lines">
              <span>Chain ID {formatLiveChainId(liveStatus, config)}</span>
              <span>Passport {statusLabel}</span>
              <span>{shortAddress(walletAddress)}</span>
            </div>
          </div>
        </aside>
      </section>

      <div className="layout">
        <nav className="sidebar" aria-label="Wallet sections">
          {tabs.map((tab) => (
            <button key={tab.id} className={`tab-button ${activeTab === tab.id ? "active" : ""}`} onClick={() => setActiveTab(tab.id)}>
              {tab.icon}
              <span>{tab.label}</span>
            </button>
          ))}
        </nav>

        <section className="main-stack">
          {activeTab === "wallet" && (
            <WalletPanel
              walletAddress={walletAddress}
              setWalletAddress={setWalletAddress}
              config={config}
              security={security}
              liveStatus={liveStatus}
              refreshAll={refreshAll}
              busy={busy}
            />
          )}

          {activeTab === "apply" && (
            <ApplyPanel
              steps={steps}
              challenge={challenge}
              verification={verification}
              authorization={authorization}
              selfieHash={selfieHash}
              busy={busy}
              message={message}
              requestChallenge={requestChallenge}
              generateSelfieProof={generateSelfieProof}
              verifyLiveness={verifyLiveness}
              authorizeMint={authorizeMint}
            />
          )}

          {activeTab === "card" && (
            <PassportCardPanel
              security={security}
              config={config}
              busy={busy}
              message={message}
              refreshAll={refreshAll}
            />
          )}
        </section>
      </div>

      <nav className="mobile-tabbar" aria-label="Wallet sections">
        {tabs.map((tab) => (
          <button key={tab.id} className={`tab-button ${activeTab === tab.id ? "active" : ""}`} onClick={() => setActiveTab(tab.id)} title={tab.label}>
            {tab.icon}
            <span>{tab.label}</span>
          </button>
        ))}
      </nav>
    </main>
  );
}

function WalletPanel({
  walletAddress,
  setWalletAddress,
  config,
  security,
  liveStatus,
  refreshAll,
  busy
}: {
  walletAddress: string;
  setWalletAddress: (value: string) => void;
  config: PassportConfig | null;
  security: PassportSecurity | null;
  liveStatus: LiveStatus | null;
  refreshAll: () => Promise<void>;
  busy: boolean;
}) {
  const [selectedTokenSymbol, setSelectedTokenSymbol] = useState<TokenSymbol>("ARX");
  const [sendAsset, setSendAsset] = useState<TokenSymbol>("ARX");
  const [sendRecipient, setSendRecipient] = useState("");
  const [sendAmount, setSendAmount] = useState("25");
  const [isSendPanelVisible, setIsSendPanelVisible] = useState(false);
  const [isNetworkAdded, setIsNetworkAdded] = useState(false);
  const [walletNotice, setWalletNotice] = useState("");
  const [sendPreview, setSendPreview] = useState<SendPreview | null>(null);

  const selectedToken = WALLET_TOKENS.find((token) => token.symbol === selectedTokenSymbol) ?? WALLET_TOKENS[1];
  const activeSendToken = WALLET_TOKENS.find((token) => token.symbol === sendAsset) ?? WALLET_TOKENS[1];
  const chainID = formatLiveChainId(liveStatus, config);
  const latestBlock = formatLiveBlock(liveStatus);
  const walletMode = security?.passport?.valid ? "Passport verified" : walletAddress ? "Saved session" : "Link wallet";
  const statusMessage = security?.access.reason ?? liveStatus?.status ?? "Wallet state ready.";

  function copyWallet() {
    void navigator.clipboard?.writeText(walletAddress);
    setWalletNotice("Wallet address copied.");
  }

  function handleBuy() {
    window.open(RARX_BUY_URL, "_blank", "noopener,noreferrer");
    setWalletNotice("Opening thirdweb rARX buy page.");
  }

  function revealSendPanel() {
    setIsSendPanelVisible(true);
    setWalletNotice("Send panel ready. Browser transaction signing is the next build step.");
  }

  function prepareSend() {
    if (!sendRecipient.trim() || !sendRecipient.startsWith("0x")) {
      setWalletNotice("Enter a valid 0x recipient before preparing the send.");
      return;
    }
    if (!sendAmount.trim() || Number(sendAmount) <= 0) {
      setWalletNotice("Enter an amount greater than zero.");
      return;
    }
    const nextPreview = {
      asset: activeSendToken.symbol,
      recipient: sendRecipient.trim(),
      amount: sendAmount.trim(),
      network: activeSendToken.networkLabel,
      helperText: activeSendToken.helperText
    };
    setSendPreview(nextPreview);
    setWalletNotice(`Prepared ${nextPreview.amount} ${nextPreview.asset} for ${shortAddress(nextPreview.recipient)}.`);
  }

  function chooseSendAsset(symbol: TokenSymbol) {
    const token = WALLET_TOKENS.find((item) => item.symbol === symbol) ?? WALLET_TOKENS[1];
    setSendAsset(symbol);
    setSendAmount(token.defaultAmount);
    setSendPreview(null);
  }

  return (
    <>
      <div className="panel wallet-dashboard">
        <div className="wallet-hero">
          <div className="wallet-identity">
            <div className="wallet-avatar">
              <Wallet size={24} />
            </div>
            <div>
              <h2>Athera Wallet</h2>
              <p>{shortAddress(walletAddress)}</p>
            </div>
          </div>
          <div className="wallet-tools">
            <button className="icon-button" onClick={copyWallet} title="Copy wallet address">
              <Copy size={18} />
            </button>
            <button className="icon-button" onClick={() => setWalletNotice("QR display is staged for the next browser signing pass.")} title="Show wallet QR">
              <QrCode size={18} />
            </button>
          </div>
        </div>

        <div className="field compact-field">
          <label>Wallet address</label>
          <input value={walletAddress} onChange={(event) => setWalletAddress(event.target.value)} />
        </div>

        <div className="balance-panel">
          <div className="balance-heading">
            <div>
              <span>Portfolio</span>
              <div className="token-menu">
                <TokenLogo token={selectedToken} />
                <strong>{selectedToken.symbol}</strong>
                <ChevronDown size={15} />
              </div>
            </div>
            <select value={selectedTokenSymbol} onChange={(event) => setSelectedTokenSymbol(event.target.value as TokenSymbol)} aria-label="Portfolio token">
              {WALLET_TOKENS.map((token) => (
                <option key={token.symbol} value={token.symbol}>
                  {token.symbol}
                </option>
              ))}
            </select>
          </div>

          <div className="balance-value">{displayTokenBalance(selectedToken)}</div>
          <p>{statusMessage}</p>
          <span className="mode-pill">{walletMode}</span>

          <div className="wallet-grid wallet-grid-compact">
            <Metric label="Gas" value="WAAX" />
            <Metric label="Token" value="ARX" />
            <Metric label="Mode" value={walletMode} />
            <Metric label="Block" value={latestBlock} />
          </div>
        </div>

        <div className="wallet-action-strip">
          <button className="quick-action buy-action" onClick={handleBuy}>
            <CreditCard size={20} />
            <span>Buy</span>
            <TokenLogo token={WALLET_TOKENS[2]} />
          </button>
          <button className="quick-action send-action" onClick={revealSendPanel}>
            <SendHorizontal size={20} />
            <span>Send</span>
            <TokenLogo token={activeSendToken} />
          </button>
          <button className="secondary-button" onClick={refreshAll} disabled={busy}>
            {busy ? <Loader2 size={18} /> : <RefreshCcw size={18} />}
            Refresh
          </button>
          <button className="secondary-button" onClick={() => setWalletNotice("Wallet import is staged for browser provider integration.")}>
            <ExternalLink size={18} />
            Import
          </button>
        </div>

        {walletNotice && <p className="notice">{walletNotice}</p>}
      </div>

      {isSendPanelVisible && (
        <div className="panel send-panel">
          <div className="panel-header compact-header">
            <h2>Send</h2>
            <span>{activeSendToken.networkLabel}</span>
          </div>

          <div className="asset-picker" aria-label="Send asset">
            {WALLET_TOKENS.map((token) => (
              <button
                key={token.symbol}
                className={`asset-choice ${sendAsset === token.symbol ? "active" : ""}`}
                onClick={() => chooseSendAsset(token.symbol)}
              >
                <TokenLogo token={token} />
                <span>{token.symbol}</span>
              </button>
            ))}
          </div>

          <div className="send-grid">
            <div className="field">
              <label>Recipient</label>
              <input value={sendRecipient} onChange={(event) => setSendRecipient(event.target.value)} placeholder="0x..." />
            </div>
            <div className="field">
              <label>Amount</label>
              <input value={sendAmount} onChange={(event) => setSendAmount(event.target.value)} inputMode="decimal" />
            </div>
          </div>

          <div className="send-helper">
            <RegistryField label="Balance" value={displayTokenBalance(activeSendToken)} />
            <RegistryField label="Network" value={activeSendToken.networkLabel} />
            <RegistryField label="Token" value={activeSendToken.tokenAddress} />
            <RegistryField label="Rule" value={activeSendToken.helperText} />
          </div>

          <button className="primary-button" onClick={prepareSend}>
            <Send size={18} />
            Prepare Send
          </button>

          {sendPreview && (
            <div className="preview-box">
              <strong>{sendPreview.amount} {sendPreview.asset}</strong>
              <span>{sendPreview.network}</span>
              <p>{sendPreview.helperText}</p>
              <code>{sendPreview.recipient}</code>
            </div>
          )}
        </div>
      )}

      <div className="panel">
        <div className="panel-header compact-header">
          <h2>Tokens</h2>
          <span>Core</span>
        </div>
        <div className="token-list">
          {WALLET_TOKENS.map((token) => (
            <button key={token.symbol} className="token-row" onClick={() => setSelectedTokenSymbol(token.symbol)}>
              <TokenLogo token={token} />
              <span className="token-meta">
                <strong>{token.name}</strong>
                <small>{token.helperText}</small>
              </span>
              <span className="token-balance">
                <strong>{displayTokenBalance(token)}</strong>
                <small>{token.valueText}</small>
              </span>
            </button>
          ))}
        </div>
      </div>

      <div className="panel">
        <div className="panel-header compact-header">
          <h2>Token Details</h2>
          <span>ARX + WAAX + rARX + AVAX</span>
        </div>
        <div className="token-detail-grid">
          {WALLET_TOKENS.map((token) => (
            <div key={token.symbol} className="token-detail-card">
              <div>
                <TokenLogo token={token} />
                <strong>{token.symbol}</strong>
              </div>
              <p>{token.name}</p>
              <small>{token.networkLabel}</small>
              <code>{token.tokenAddress}</code>
            </div>
          ))}
        </div>
      </div>

      <div className="panel network-panel">
        <div className="panel-header compact-header">
          <h2>Network</h2>
          <span>{isNetworkAdded ? "Added" : "Auto-add"}</span>
        </div>
        <div className="network-row">
          <div className="network-icon">
            {isNetworkAdded ? <ShieldCheck size={24} /> : <Network size={24} />}
          </div>
          <div>
            <strong>Athera</strong>
            <p>Chain ID {chainID} • WAAX</p>
            <code>{ATHERA_RPC_URL}</code>
          </div>
        </div>
        <button className="primary-button" onClick={() => setIsNetworkAdded((value) => !value)}>
          <PlusCircle size={18} />
          {isNetworkAdded ? "Network Added" : "Add Athera Network"}
        </button>
      </div>

      <div className="panel">
        <div className="panel-header compact-header">
          <h2>RPC Diagnostics</h2>
          <span>{busy ? "Loading" : liveStatus?.ok === false ? "Offline" : "Live"}</span>
        </div>
        <div className="diagnostic-list">
          <DiagnosticRow label="Chain ID" value={chainID} />
          <DiagnosticRow label="Latest Block" value={latestBlock} />
          <DiagnosticRow label="Active RPC" value="Backend live feed" />
          <DiagnosticRow label="Active RPC URL" value={`${API_BASE}/api/athera-live`} />
          <DiagnosticRow label="Wallet" value={walletAddress} />
          <DiagnosticRow label="ARX Contract" value={ARX_CONTRACT} />
          <DiagnosticRow label="Public RPC" value={ATHERA_RPC_URL} />
          <DiagnosticRow label="Avalanche RPC" value={AVALANCHE_RPC_URL} />
          <DiagnosticRow label="Passport Fee" value={`${config?.requiredFeeRARX ?? "358"} rARX`} />
        </div>
        {liveStatus?.error && <p className="notice">{liveStatus.error}</p>}
      </div>
    </>
  );
}

function TokenLogo({ token }: { token: WalletToken }) {
  return (
    <span className="token-logo token-logo-image" style={{ "--token-accent": token.accent } as React.CSSProperties} aria-label={token.symbol}>
      <img src={token.logo} alt="" />
    </span>
  );
}

function DiagnosticRow({ label, value }: { label: string; value: string }) {
  return (
    <div className="diagnostic-row">
      <span>{label}</span>
      <code>{value}</code>
    </div>
  );
}

function ApplyPanel({
  steps,
  challenge,
  verification,
  authorization,
  selfieHash,
  busy,
  message,
  requestChallenge,
  generateSelfieProof,
  verifyLiveness,
  authorizeMint
}: {
  steps: Array<{ title: string; value: string; complete: boolean }>;
  challenge: Challenge | null;
  verification: Verification | null;
  authorization: Authorization | null;
  selfieHash: string;
  busy: boolean;
  message: string;
  requestChallenge: () => Promise<void>;
  generateSelfieProof: () => Promise<void>;
  verifyLiveness: () => Promise<void>;
  authorizeMint: () => Promise<void>;
}) {
  return (
    <>
      <div className="panel">
        <div className="panel-header">
          <h2>Apply for Passport</h2>
          <span>{authorization ? "Ready" : verification ? "Verified" : "MVP"}</span>
        </div>

        <div className="step-list">
          {steps.map((step, index) => (
            <div key={step.title} className={`step ${step.complete ? "complete" : ""}`}>
              <BadgeCheck size={20} color={step.complete ? "#20bde9" : "#f4b849"} />
              <strong>{index + 1}. {step.title}</strong>
              <div className="muted">{step.value}</div>
            </div>
          ))}
        </div>

        <div className="action-row" style={{ marginTop: 18 }}>
          <button className="primary-button" onClick={requestChallenge} disabled={busy}>
            <Fingerprint size={18} />
            Request Challenge
          </button>
          <button className="secondary-button" onClick={generateSelfieProof} disabled={busy}>
            Generate Proof Hash
          </button>
          <button className="primary-button" onClick={verifyLiveness} disabled={busy || !challenge || !selfieHash}>
            Verify Liveness
          </button>
          <button className="primary-button" onClick={authorizeMint} disabled={busy || !verification}>
            <Send size={18} />
            Authorize Mint
          </button>
        </div>

        {message && <p className="notice">{message}</p>}
      </div>

      <div className="panel split">
        <div>
          <div className="panel-header">
            <h2>Passport Proof</h2>
            <span>{authorization ? "Signed" : "Local"}</span>
          </div>
          <div className="registry-row">
            <RegistryField label="Challenge" value={challenge?.id ?? "Not requested"} />
            <RegistryField label="Selfie proof hash" value={compactHash(selfieHash)} />
            <RegistryField label="Verification" value={verification?.id ?? "Not created"} />
            <RegistryField label="Issuer" value={authorization ? shortAddress(authorization.issuer) : "Pending"} />
          </div>
        </div>
        <pre className="json-box">
          {JSON.stringify({ challenge, verification, authorization }, null, 2)}
        </pre>
      </div>
    </>
  );
}

function PassportCardPanel({
  security,
  config,
  busy,
  message,
  refreshAll
}: {
  security: PassportSecurity | null;
  config: PassportConfig | null;
  busy: boolean;
  message: string;
  refreshAll: () => Promise<void>;
}) {
  const passport = security?.passport;

  return (
    <>
      <div className="panel">
        <div className="panel-header">
          <h2>Passport Card</h2>
          <span>{passport?.found ? "Registry" : "Not loaded"}</span>
        </div>

        <img src={passportCard} className="passport-card-image" alt="Athera Passport ID number one" />

        <div className="action-row" style={{ marginTop: 16 }}>
          <button className="primary-button" onClick={refreshAll} disabled={busy}>
            {busy ? <Loader2 size={18} /> : <RefreshCcw size={18} />}
            Refresh Passport Card
          </button>
          <button className="secondary-button" onClick={() => void navigator.clipboard?.writeText(JSON.stringify(security, null, 2))}>
            <Clipboard size={18} />
            Copy Verification JSON
          </button>
        </div>

        {message && <p className="notice">{message}</p>}
      </div>

      <div className="panel">
        <div className="panel-header">
          <h2>Registry Record</h2>
          <span>{passport?.status ?? "Not loaded"}</span>
        </div>

        <div className="registry-row">
          <RegistryField label="Passport ID" value={passport?.passportId ?? "Not found"} />
          <RegistryField label="Valid" value={passport?.valid ? "Yes" : "No"} />
          <RegistryField label="Wallet" value={passport?.wallet ?? security?.walletAddress ?? FIRST_WALLET} />
          <RegistryField label="Verification Level" value={passport ? `Level ${passport.verificationLevel}` : "Pending"} />
          <RegistryField label="Created" value={passport?.createdAt ?? "Not issued"} />
          <RegistryField label="Expires" value={passport?.expiresAt ?? "Not issued"} />
          <RegistryField label="Issuer" value={passport?.issuer ?? "Not loaded"} />
          <RegistryField label="Registry" value={config?.registryAddress ?? security?.registry ?? "Not loaded"} />
          <RegistryField label="Proof Hash" value={passport?.proofHash ?? "Not loaded"} />
          <RegistryField label="Nullifier Hash" value={passport?.nullifierHash ?? "Not loaded"} />
        </div>
      </div>
    </>
  );
}

function Metric({ label, value }: { label: string; value: string }) {
  return (
    <div className="metric">
      <label>{label}</label>
      <strong>{value}</strong>
    </div>
  );
}

function RegistryField({ label, value }: { label: string; value: string }) {
  return (
    <div className="registry-field">
      <label>{label}</label>
      <div>{value}</div>
    </div>
  );
}

createRoot(document.getElementById("root")!).render(<App />);
