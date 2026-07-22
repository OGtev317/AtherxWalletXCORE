import assert from "node:assert/strict";
import { describe, it } from "node:test";
import { network } from "hardhat";

describe("AtheraPrivateMessenger", async () => {
  const { ethers } = await network.connect();

  async function deployFixture() {
    const [owner, sender, recipient, relayer] = await ethers.getSigners();
    const Messenger = await ethers.getContractFactory("AtheraPrivateMessenger", owner);
    const messenger = await Messenger.deploy(0n);
    await messenger.waitForDeployment();
    return { messenger, owner, sender, recipient, relayer };
  }

  it("registers a wallet messaging key", async () => {
    const { messenger, recipient } = await deployFixture();

    await messenger
      .connect(recipient)
      .registerMessagingKey("0x1234", "0xabcd", 1);

    const key = await messenger.getMessagingKey(recipient.address);
    assert.equal(key.version, 1n);
    assert.equal(key.messagingPublicKey, "0x1234");
    assert.equal(key.scanPublicKey, "0xabcd");
  });

  it("posts direct encrypted messages without plaintext fields", async () => {
    const { messenger, sender, recipient } = await deployFixture();
    await messenger
      .connect(recipient)
      .registerMessagingKey("0x1234", "0xabcd", 1);

    const tx = await messenger
      .connect(sender)
      .sendDirectEncryptedMessage(
        recipient.address,
        ethers.id("thread-1"),
        "0xeeee",
        "0xc1c2c3"
      );
    const receipt = await tx.wait();

    const event = receipt.logs
      .map((log) => {
        try {
          return messenger.interface.parseLog(log);
        } catch {
          return undefined;
        }
      })
      .find((parsed) => parsed?.name === "DirectEncryptedMessagePosted");

    assert.ok(event);
    assert.equal(event.args.from, sender.address);
    assert.equal(event.args.to, recipient.address);
    assert.equal(event.args.encryptedEnvelope, "0xeeee");
    assert.equal(event.args.ciphertext, "0xc1c2c3");
  });

  it("posts private relayed messages with only inbox tags", async () => {
    const { messenger, relayer } = await deployFixture();
    const inboxTag = ethers.id("recipient-visible-only-offchain");
    const threadId = ethers.id("private-thread");
    const nullifier = ethers.id("one-time-nullifier");

    const tx = await messenger
      .connect(relayer)
      .postPrivateMessage(inboxTag, threadId, nullifier, "0xaabb", "0xccdd");
    const receipt = await tx.wait();

    const event = receipt.logs
      .map((log) => {
        try {
          return messenger.interface.parseLog(log);
        } catch {
          return undefined;
        }
      })
      .find((parsed) => parsed?.name === "PrivateMessagePosted");

    assert.ok(event);
    assert.equal(event.args.inboxTag, inboxTag);
    assert.equal(event.args.threadId, threadId);
    assert.equal(event.args.encryptedEnvelope, "0xaabb");
    assert.equal(event.args.ciphertext, "0xccdd");

    await assert.rejects(
      messenger
        .connect(relayer)
        .postPrivateMessage(inboxTag, threadId, nullifier, "0xaabb", "0xccdd"),
      /NullifierAlreadyUsed/
    );
  });
});
