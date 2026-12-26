import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

// Resolve paths relative to this file so the harness runs from any checkout location.
const harnessDir = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(harnessDir, "..");
import bs58 from "bs58";
import { VersionedTransaction } from "@solana/web3.js";
import {
  signature,
  assertIsSignature,
  isSignature,
  getBase58Encoder,
  getTransactionDecoder,
} from "@solana/kit";

const receipt = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "receipts/edgenet_sample.json"), "utf8")
);
const pkgKit = JSON.parse(
  fs.readFileSync(path.join(harnessDir, "node_modules/@solana/kit/package.json"), "utf8")
);
const pkgWeb3 = JSON.parse(
  fs.readFileSync(path.join(harnessDir, "node_modules/@solana/web3.js/package.json"), "utf8")
);
const pkgBs58 = JSON.parse(
  fs.readFileSync(path.join(harnessDir, "node_modules/bs58/package.json"), "utf8")
);

const primary = receipt.primarySample;
const longSig = primary.signatures0;
const shortSig = primary.txidShortSig;
const rawTxBytes = Uint8Array.from(Buffer.from(primary.rawTxBase64, "base64"));

const results = [];

function runTest(id, pkgName, target, fn) {
  try {
    const out = fn();
    results.push({ id, package: pkgName, target, passed: true, outcome: String(out), error: null });
  } catch (e) {
    const msg = e && typeof e === "object" ? (e.message || String(e)) : String(e);
    const code = e && typeof e === "object" && "context" in e ? e.context : undefined;
    results.push({
      id,
      package: pkgName,
      target,
      passed: false,
      outcome: "REJECTED",
      error: msg,
      ...(code ? { errorContext: code } : {}),
    });
  }
}

// 1. @solana/kit signature(longSig)
runTest("ts_kit_signature_long", "@solana/kit " + pkgKit.version, "signature(signatures[0]) (5,099 chars)", () => {
  return signature(longSig);
});

// 2. @solana/kit assertIsSignature(longSig)
runTest("ts_kit_assert_is_signature_long", "@solana/kit " + pkgKit.version, "assertIsSignature(signatures[0]) (5,099 chars)", () => {
  assertIsSignature(longSig);
  return "VALID";
});

// 3. @solana/kit isSignature(longSig) vs isSignature(shortSig)
runTest("ts_kit_is_signature_check", "@solana/kit " + pkgKit.version, "isSignature(longSig) vs isSignature(shortSig)", () => {
  const longOk = isSignature(longSig);
  const shortOk = isSignature(shortSig);
  if (longOk) throw new Error("Unexpectedly accepted longSig");
  return "isSignature(longSig)=" + longOk + ", isSignature(shortSig)=" + shortOk;
});

// 4. @solana/kit signature(shortSig) control
runTest("ts_kit_signature_short_control", "@solana/kit " + pkgKit.version, "signature(txidShortSig) (87 chars)", () => {
  const s = signature(shortSig);
  return "Accepted 87-char txid: " + s.slice(0, 16) + "...";
});

// 5. @solana/kit getBase58Encoder() 64-byte length check
runTest("ts_kit_base58_encoder_64b_check", "@solana/kit " + pkgKit.version, "getBase58Encoder().encode(signatures[0]) vs 64-byte invariant", () => {
  const enc = getBase58Encoder();
  const bytes = enc.encode(longSig);
  if (bytes.length !== 64) {
    throw new Error("Expected 64-byte signature, got " + bytes.length + " bytes");
  }
  return "64 bytes";
});

// 6. @solana/kit getTransactionDecoder().decode(rawTxBytes)
runTest("ts_kit_transaction_decoder_raw", "@solana/kit " + pkgKit.version, "getTransactionDecoder().decode(raw 0x82 TxV2 bytes, 4,126 B)", () => {
  const dec = getTransactionDecoder();
  const tx = dec.decode(rawTxBytes);
  return "Decoded sigs=" + Object.keys(tx.signatures || {}).length;
});

// 7. @solana/web3.js VersionedTransaction.deserialize(rawTxBytes)
runTest("ts_web3js_versioned_tx_deserialize_raw", "@solana/web3.js " + pkgWeb3.version, "VersionedTransaction.deserialize(raw 0x82 TxV2 bytes, 4,126 B)", () => {
  const tx = VersionedTransaction.deserialize(rawTxBytes);
  return "Deserialized version=" + tx.version + ", sigs=" + tx.signatures.length;
});

// 8. bs58 decode 64-byte check
runTest("ts_bs58_decode_64b_check", "bs58 " + pkgBs58.version, "bs58.decode(signatures[0]) 64-byte length assertion", () => {
  const bytes = bs58.decode(longSig);
  if (bytes.length !== 64) {
    throw new Error("Decoded byte length " + bytes.length + " != 64 (overflow by " + (bytes.length - 64) + " bytes)");
  }
  return "64 bytes";
});

fs.writeFileSync(path.join(harnessDir, "ts_results.json"), JSON.stringify(results, null, 2));
console.log(JSON.stringify(results, null, 2));
