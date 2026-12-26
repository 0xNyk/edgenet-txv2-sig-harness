const fs = require("fs");
const path = require("path");

const RPC = "https://edgenet.solana.com";

async function rpc(method, params = []) {
  const res = await fetch(RPC, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ jsonrpc: "2.0", id: 1, method, params }),
  });
  return await res.json();
}

const B58_ALPHABET = "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz";
const B58_MAP = new Map([...B58_ALPHABET].map((c, i) => [c, BigInt(i)]));

function bs58Decode(str) {
  let num = 0n;
  for (const ch of str) {
    const val = B58_MAP.get(ch);
    if (val === undefined) throw new Error("Invalid base58 char: " + ch);
    num = num * 58n + val;
  }
  const bytes = [];
  while (num > 0n) {
    bytes.push(Number(num & 0xffn));
    num >>= 8n;
  }
  bytes.reverse();
  let leadingZeros = 0;
  for (const ch of str) {
    if (ch === "1") leadingZeros++;
    else break;
  }
  return Uint8Array.from([...new Array(leadingZeros).fill(0), ...bytes]);
}

async function main() {
  const capturedAtUtc = new Date().toISOString();
  const versionRes = await rpc("getVersion");
  const slotRes = await rpc("getSlot", [{ commitment: "finalized" }]);
  const tipSlot = slotRes.result;
  const blocksRes = await rpc("getBlocks", [tipSlot - 40, tipSlot, { commitment: "finalized" }]);
  const blocks = (blocksRes.result || []).slice().reverse();

  console.log("Version:", JSON.stringify(versionRes.result));
  console.log("Finalized tip slot:", tipSlot, "Recent blocks count:", blocks.length);

  let foundSamples = [];
  let blockChecked = 0;
  let versionCounts = {};
  let sigLenCounts = {};
  let decodedLenCounts = {};

  for (const slot of blocks) {
    blockChecked++;
    const blkJson = await rpc("getBlock", [
      slot,
      { encoding: "json", transactionDetails: "full", rewards: false, maxSupportedTransactionVersion: 2 },
    ]);
    if (!blkJson.result || !blkJson.result.transactions || blkJson.result.transactions.length === 0) continue;

    const blkB64 = await rpc("getBlock", [
      slot,
      { encoding: "base64", transactionDetails: "full", rewards: false, maxSupportedTransactionVersion: 2 },
    ]);

    const txsJson = blkJson.result.transactions;
    const txsB64 = blkB64.result ? blkB64.result.transactions : [];

    for (let i = 0; i < txsJson.length; i++) {
      const txJ = txsJson[i];
      const txB = txsB64[i];
      const ver = String(txJ.version);
      versionCounts[ver] = (versionCounts[ver] || 0) + 1;

      const sig0 = txJ.transaction?.signatures?.[0] || "";
      const sigLen = sig0.length;
      sigLenCounts[sigLen] = (sigLenCounts[sigLen] || 0) + 1;

      const sig0Bytes = bs58Decode(sig0);
      decodedLenCounts[sig0Bytes.length] = (decodedLenCounts[sig0Bytes.length] || 0) + 1;

      if (foundSamples.length < 5 && sigLen > 100) {
        const rawB64 = Array.isArray(txB?.transaction) ? txB.transaction[0] : null;
        const rawBytes = rawB64 ? Buffer.from(rawB64, "base64") : null;

        foundSamples.push({
          slot,
          blockTime: blkJson.result.blockTime,
          txIndex: i,
          version: txJ.version,
          signatureCount: txJ.transaction.signatures.length,
          signatures0: sig0,
          signatures0Base58Len: sig0.length,
          signatures0DecodedByteLen: sig0Bytes.length,
          signatures0First8BytesHex: Buffer.from(sig0Bytes.slice(0, 8)).toString("hex"),
          rawTxBase64: rawB64,
          rawTxByteLen: rawBytes ? rawBytes.length : null,
          rawTxFirst16BytesHex: rawBytes ? rawBytes.subarray(0, 16).toString("hex") : null,
          feeLamports: txJ.meta?.fee ?? null,
          computeUnitsConsumed: txJ.meta?.computeUnitsConsumed ?? null,
          err: txJ.meta?.err ?? null,
          accountKeysCount: txJ.transaction?.message?.accountKeys?.length ?? null,
          explorerUrl: "https://explorer.solana.com/tx/" + sig0 + "?cluster=custom&customUrl=https%3A%2F%2Fedgenet.solana.com",
          jsonTx: txJ,
        });
      }
    }
    if (foundSamples.length >= 5 && blockChecked >= 10) break;
  }

  console.log("Blocks checked:", blockChecked);
  console.log("Version counts:", JSON.stringify(versionCounts));
  console.log("signatures[0] Base58 length distribution:", JSON.stringify(sigLenCounts));
  console.log("signatures[0] decoded byte length distribution:", JSON.stringify(decodedLenCounts));
  console.log("Captured samples:", foundSamples.length);

  if (foundSamples.length === 0) {
    throw new Error("No long-signature TxV2 transactions found in recent blocks!");
  }

  const primary = foundSamples[0];
  console.log("Primary sample:", JSON.stringify({
    slot: primary.slot,
    version: primary.version,
    sig0Len: primary.signatures0Base58Len,
    sig0DecodedBytes: primary.signatures0DecodedByteLen,
    sig0First8Hex: primary.signatures0First8BytesHex,
    rawTxBytes: primary.rawTxByteLen,
    rawTxFirst16Hex: primary.rawTxFirst16BytesHex,
    fee: primary.feeLamports,
    cu: primary.computeUnitsConsumed,
    err: primary.err,
  }));

  const rpcTests = {};
  rpcTests.getBlock_maxVer0 = await rpc("getBlock", [
    primary.slot,
    { encoding: "json", transactionDetails: "full", rewards: false, maxSupportedTransactionVersion: 0 },
  ]);
  rpcTests.getBlock_maxVer2_signatures = await rpc("getBlock", [
    primary.slot,
    { encoding: "json", transactionDetails: "signatures", rewards: false, maxSupportedTransactionVersion: 2 },
  ]);
  rpcTests.getTransaction_default = await rpc("getTransaction", [
    primary.signatures0,
    { encoding: "json" },
  ]);
  rpcTests.getTransaction_maxVer0 = await rpc("getTransaction", [
    primary.signatures0,
    { encoding: "json", maxSupportedTransactionVersion: 0 },
  ]);
  rpcTests.getTransaction_maxVer2 = await rpc("getTransaction", [
    primary.signatures0,
    { encoding: "json", maxSupportedTransactionVersion: 2 },
  ]);
  rpcTests.getSignatureStatuses_default = await rpc("getSignatureStatuses", [
    [primary.signatures0],
  ]);
  rpcTests.getSignatureStatuses_history = await rpc("getSignatureStatuses", [
    [primary.signatures0],
    { searchTransactionHistory: true },
  ]);

  console.log("RPC behavior tests:");
  for (const [k, v] of Object.entries(rpcTests)) {
    if (v && v.error) {
      console.log(" ", k, "-> ERROR:", JSON.stringify(v.error));
    } else if (k === "getBlock_maxVer2_signatures") {
      const sigs = v?.result?.signatures || [];
      console.log(" ", k, "-> OK, count:", sigs.length, "first len:", sigs[0]?.length);
    } else if (k.startsWith("getSignatureStatuses")) {
      console.log(" ", k, "-> OK:", JSON.stringify(v?.result));
    } else {
      console.log(" ", k, "-> OK, keys:", JSON.stringify(Object.keys(v?.result || {})));
    }
  }

  const receipt = {
    capturedAtUtc,
    rpcEndpoint: RPC,
    version: versionRes.result,
    finalizedTipSlot: tipSlot,
    blocksChecked: blockChecked,
    versionCounts,
    sigLenCounts,
    decodedLenCounts,
    primarySample: primary,
    additionalSamples: foundSamples.slice(1).map(({ jsonTx, ...rest }) => rest),
    rpcBehaviorTests: rpcTests,
  };

  fs.writeFileSync(path.join(__dirname, "receipts/edgenet_sample.json"), JSON.stringify(receipt, null, 2));
  console.log("Saved receipts/edgenet_sample.json");
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
