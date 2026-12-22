# Draft X Post for @nykdotdev (Pending nyk's Approval)

## Post 1 (Attach: assets/edgenet-txv2-sig-card.png | NO links in Post 1)

Live @solana Edgenet's own RPC rejects the transaction signature it just returned to you.

Every TxV2 (0x82) transaction in getBlock(transactionDetails: "full") on Edgenet (5.0.0-alpha.2, slot 2118255) emits a 5,099-char Base58 string in signatures[0] (3,734 decoded bytes vs 64 B Ed25519). Pass that string back to getTransaction (even with maxSupportedTransactionVersion: 2) or getSignatureStatuses, and Edgenet rejects its own output with -32602 Invalid param: WrongSize.

I built a compiled Rust, TypeScript, and Lean 4 breakage harness against live slot 2118255 (4,126 B raw tx, 12,369 CU, 5,000 lamports):
- solana-signature 3.6.0 Signature::from_str: WrongSize
- bs58 0.5.1 [u8; 64] fixed buffer (indexers / Yellowstone): BufferTooSmall
- solana-transaction 4.3.0 + bincode: unexpected end of file (0x82 0x01 parses as 130 sigs = 8,320 B > 4,126 B)
- @solana/kit 8.7.0 signature() / assertIsSignature(): Code 3704003 (Expected len in [64, 88]. Actual: 5099)
- @solana/kit 8.7.0 getTransactionDecoder(): Code 5663021 (version 2 unsupported, max is 1)
- @solana/web3.js 1.99.0 VersionedTransaction.deserialize(): Reached end of buffer unexpectedly

Only the 87-char (64 B padded) txid from getBlock(transactionDetails: "signatures") passes RPC lookups and SDK signature checks. Yet getTransaction(txid) still returns the 5,099-char signatures[0] inside the body.

I also proved the exact Base58 and wire-prefix disjointness bounds in Lean 4.36.0 (22 theorems, 0 sorry, 0 custom axioms).

For @anza_xyz and @solana_devs RPC, wallet, and indexer teams: should TxV2 JSON RPC normalize signatures[0] to the 64 B txid and move PQ signature payloads to a separate field, or force every downstream parser off 64 B signatures?

## Reply 1 (Post immediately after Post 1)

Live Edgenet TxV2 txid from slot 2118255 (87-char padded txid, finalized):
https://explorer.solana.com/tx/sy2FKgduH2Saa8MkT9S55UteDV7uJjZo1iwSWnM1mNBXoGzR1JRuMZxd6miL2C2bMN7vJ6RpmEWLTgF12mJjZ5x?cluster=custom&customUrl=https%3A%2F%2Fedgenet.solana.com

Reproducible Rust + TS breakage harness, raw Edgenet receipts, and Lean 4.36.0 proofs (repo ready to publish on approval):
https://github.com/0xNyk/edgenet-txv2-sig-harness

Solana PQ Readiness Index:
https://pq.vardek.xyz
