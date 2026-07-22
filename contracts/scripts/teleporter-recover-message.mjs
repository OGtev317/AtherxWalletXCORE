import { ethers } from 'ethers';

const DEFAULTS = {
  messageId: '0xf59b963f378fc3f22e555d23a99990e79fe56692f4ca926ea8e43b6017fc15d6',
  sourceRpc: 'https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc',
  destRpc: 'https://api.avax.network/ext/bc/C/rpc',
  sourceChainId: 1517,
  destChainId: 43114,
  sourceMessenger: '0x253b2784c75e510dd0ff1da844684a1ac0aa5fcf',
  destMessenger: '0x253b2784c75e510dd0ff1da844684a1ac0aa5fcf',
  feeToken: '0xb1435740f3df05e09e696013cd7e4510e2462b92',
  feeAmount: '0',
  feeDecimals: 18,
  privateKeyEnv: 'DEPLOYER_PRIVATE_KEY',
  autoSend: false,
};

const TELEPORTER_MESSENGER_ABI = [
  'function getMessageHash(bytes32 messageID) view returns (bytes32)',
  'function getFeeInfo(bytes32 messageID) view returns (address feeTokenAddress, uint256 amount)',
  'function messageReceived(bytes32 messageID) view returns (bool)',
  'function receivedFailedMessageHashes(bytes32 messageID) view returns (bool)',
  'function addFeeAmount(bytes32 messageID, address feeTokenAddress, uint256 additionalFeeAmount)',
];

const ERC20_ABI = [
  'function symbol() view returns (string)',
  'function decimals() view returns (uint8)',
  'function allowance(address owner, address spender) view returns (uint256)',
  'function approve(address spender, uint256 value) returns (bool)',
];

function parseArgs(argv) {
  const opts = { ...DEFAULTS };
  for (let i = 2; i < argv.length; i += 1) {
    const arg = argv[i];
    const next = argv[i + 1];
    switch (arg) {
      case '--message-id':
        opts.messageId = next;
        i += 1;
        break;
      case '--source-rpc':
        opts.sourceRpc = next;
        i += 1;
        break;
      case '--dest-rpc':
        opts.destRpc = next;
        i += 1;
        break;
      case '--source-messenger':
        opts.sourceMessenger = next;
        i += 1;
        break;
      case '--dest-messenger':
        opts.destMessenger = next;
        i += 1;
        break;
      case '--source-chain-id':
        opts.sourceChainId = Number(next);
        i += 1;
        break;
      case '--dest-chain-id':
        opts.destChainId = Number(next);
        i += 1;
        break;
      case '--fee-token':
        opts.feeToken = next;
        i += 1;
        break;
      case '--fee-amount':
        opts.feeAmount = next;
        i += 1;
        break;
      case '--fee-decimals':
        opts.feeDecimals = Number(next);
        i += 1;
        break;
      case '--pk-env':
        opts.privateKeyEnv = next;
        i += 1;
        break;
      case '--auto-send':
        opts.autoSend = true;
        break;
      default:
        throw new Error(`Unknown argument: ${arg}`);
    }
  }
  return opts;
}

function isZeroBytes32(v) {
  return /^0x0{64}$/i.test(v);
}

async function readStatus({ sourceMessenger, destMessenger, messageId }) {
  const sourceHash = await sourceMessenger.getMessageHash(messageId);
  const [feeTokenAddress, feeAmount] = await sourceMessenger.getFeeInfo(messageId);
  const destHash = await destMessenger.getMessageHash(messageId);
  const received = await destMessenger.messageReceived(messageId);
  const failed = await destMessenger.receivedFailedMessageHashes(messageId);

  return {
    sourceHash,
    feeTokenAddress,
    feeAmount,
    destHash,
    received,
    failed,
  };
}

function printStatus(label, status) {
  console.log(`\n[${label}]`);
  console.log(`source getMessageHash: ${status.sourceHash}`);
  console.log(`source fee token:      ${status.feeTokenAddress}`);
  console.log(`source fee amount:      ${status.feeAmount.toString()}`);
  console.log(`dest getMessageHash:    ${status.destHash}`);
  console.log(`dest messageReceived:   ${status.received}`);
  console.log(`dest failedMessage:     ${status.failed}`);
}

async function main() {
  const opts = parseArgs(process.argv);
  const messageId = ethers.getBytes(opts.messageId).length === 32 ? opts.messageId : null;
  if (!messageId) {
    throw new Error(`Invalid message id: ${opts.messageId}`);
  }

  const sourceProvider = new ethers.JsonRpcProvider(opts.sourceRpc, opts.sourceChainId);
  const destProvider = new ethers.JsonRpcProvider(opts.destRpc, opts.destChainId);

  const sourceMessengerRead = new ethers.Contract(
    opts.sourceMessenger,
    TELEPORTER_MESSENGER_ABI,
    sourceProvider,
  );
  const destMessengerRead = new ethers.Contract(
    opts.destMessenger,
    TELEPORTER_MESSENGER_ABI,
    destProvider,
  );

  const initial = await readStatus({
    sourceMessenger: sourceMessengerRead,
    destMessenger: destMessengerRead,
    messageId,
  });
  printStatus('Initial Status', initial);

  if (isZeroBytes32(initial.sourceHash)) {
    throw new Error('Source message hash is zero. This message ID is not known on source messenger.');
  }

  if (initial.received) {
    console.log('\nMessage already delivered on destination. Nothing to do.');
    return;
  }

  const feeAmountWei = ethers.parseUnits(opts.feeAmount, opts.feeDecimals);
  const messengerInterface = new ethers.Interface(TELEPORTER_MESSENGER_ABI);
  const addFeeCalldata = messengerInterface.encodeFunctionData('addFeeAmount', [
    messageId,
    opts.feeToken,
    feeAmountWei,
  ]);

  console.log('\nPrepared addFeeAmount call');
  console.log(`to:      ${opts.sourceMessenger}`);
  console.log(`data:    ${addFeeCalldata}`);
  console.log(`token:   ${opts.feeToken}`);
  console.log(`amount:  ${feeAmountWei.toString()} (raw)`);

  if (!opts.autoSend) {
    console.log('\nDry run only. Re-run with --auto-send to broadcast from source chain.');
    return;
  }

  const pk = process.env[opts.privateKeyEnv];
  if (!pk) {
    throw new Error(`Missing private key env var: ${opts.privateKeyEnv}`);
  }

  const signer = new ethers.Wallet(pk, sourceProvider);
  console.log(`\nSigner: ${signer.address}`);

  if (feeAmountWei > 0n) {
    const feeToken = new ethers.Contract(opts.feeToken, ERC20_ABI, signer);
    const symbol = await feeToken.symbol().catch(() => 'TOKEN');
    const decimals = await feeToken.decimals().catch(() => opts.feeDecimals);
    const allowance = await feeToken.allowance(signer.address, opts.sourceMessenger);
    if (allowance < feeAmountWei) {
      console.log(
        `Approving ${symbol} for messenger. Current allowance: ${allowance.toString()}, needed: ${feeAmountWei.toString()}`,
      );
      const approveTx = await feeToken.approve(opts.sourceMessenger, feeAmountWei);
      console.log(`approve tx: ${approveTx.hash}`);
      await approveTx.wait();
      console.log('approve confirmed');
    } else {
      console.log(`Allowance already sufficient for ${symbol} (${decimals} decimals).`);
    }
  }

  const sourceMessengerWrite = sourceMessengerRead.connect(signer);
  const addFeeTx = await sourceMessengerWrite.addFeeAmount(messageId, opts.feeToken, feeAmountWei);
  console.log(`addFeeAmount tx: ${addFeeTx.hash}`);
  await addFeeTx.wait();
  console.log('addFeeAmount confirmed');

  const after = await readStatus({
    sourceMessenger: sourceMessengerRead,
    destMessenger: destMessengerRead,
    messageId,
  });
  printStatus('Post-addFee Status', after);

  if (!after.received) {
    console.log('\nMessage is still pending relay on destination.');
    console.log('Next step: a Teleporter relayer must deliver this message to destination messenger.');
    if (after.failed) {
      console.log('If delivery previously failed, run retryMessageExecution on destination messenger.');
    }
  }
}

main().catch((err) => {
  console.error('\nteleporter-recover-message failed');
  console.error(err?.message ?? err);
  process.exit(1);
});
