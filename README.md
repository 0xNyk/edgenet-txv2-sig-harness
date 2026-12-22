# Edgenet TxV2 Signature Breakage Harness + Lean 4 Wire-Bound Spec

Directly measured live Solana Edgenet (`https://edgenet.solana.com`, `solana-core 5.0.0-alpha.2`, slot `2118255`) breakage harness showing how TxV2 (`0x82`) `signatures[0]` payloads break Edgenet's own RPC round-trip lookups, Rust SDKs, TypeScript SDKs, and fixed 64-byte indexers, paired with a Lean 4.36.0 formal wire/signature-bound proof.

## Key Directly Measured Findings (Slot 2118255)

- **Edgenet node version:** `5.0.0-alpha.2` (`feature-set: 1495167912`), 100% TxV2 across 13 scanned finalized blocks.
- **`getBlock(transactionDetails: "full", maxSupportedTransactionVersion: 2)`:** returns `transaction.signatures[0]` as a **5,099-character Base58 string** that decodes to **3,734 bytes** (58.34x larger than a 64-byte Ed25519 signature; first byte `0x01`, located at byte offset `392..4126` of the 4,126-byte raw `0x82` wire transaction; 12,369 CU, 5,000 lamports fee).
- **`getBlock(transactionDetails: "signatures", maxSupportedTransactionVersion: 2)`:** returns an **87-character Base58 string** (`sy2FKgduH2Saa8MkT9S55UteDV7uJjZo1iwSWnM1mNBXoGzR1JRuMZxd6miL2C2bMN7vJ6RpmEWLTgF12mJjZ5x`) that decodes to **64 bytes** (32-byte hash + 32 bytes of `0xff` padding).
- **RPC Self-Rejection:** Passing the 5,099-char `signatures[0]` returned by `getBlock(full)` or `getTransaction(shortTxid)` back into `getTransaction` (even with `maxSupportedTransactionVersion: 2`) or `getSignatureStatuses` fails with `-32602 Invalid param: WrongSize`.
- **Rust (`rustc 1.100.1`):**
  - `solana-signature 3.6.0` `Signature::from_str`: `WrongSize (string decoded to wrong size for signature)`
  - `bs58 0.5.1` `decode().onto(&mut [0u8; 64])`: `BufferTooSmall`
  - `solana-transaction 4.3.0` + `bincode 1.3.3` `deserialize::<VersionedTransaction>` on raw `0x82` wire bytes: `io error: unexpected end of file`
- **TypeScript (Node v24.24.0):**
  - `@solana/kit 8.7.0` `signature()` / `assertIsSignature()`: Code `3704003`, `Expected base58-encoded signature string of length in the range [64, 88]. Actual length: 5099.`
  - `@solana/kit 8.7.0` `getTransactionDecoder().decode(raw)`: Code `5663021`, `This version of Kit does not support decoding transactions with version 2. The current max supported version is 1.`
  - `@solana/web3.js 1.99.0` `VersionedTransaction.deserialize(raw)`: `Reached end of buffer unexpectedly`
- **Lean 4.36.0 Formal Spec (`lean/TxV2SignatureBounds.lean`):** 22 theorems proved, 0 `sorry`, 0 custom axioms (`propext`, `Quot.sound` only).

## Reproducing Locally

```bash
# 1. Capture fresh live Edgenet sample
node capture_edgenet.js

# 2. Run compiled Rust breakage harness
cd rust-harness && cargo run --release

# 3. Run TypeScript breakage harness
cd ts-harness && npm install && node test_breakage.mjs

# 4. Build Lean 4 formal spec
cd lean && lake build
```
