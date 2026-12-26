use base64::Engine;
use serde::Serialize;
use serde_json::Value;
use solana_signature::Signature;
use solana_transaction::versioned::VersionedTransaction;
use std::fs;
use std::str::FromStr;

#[derive(Serialize)]
struct TestResult {
    id: String,
    crate_name: String,
    target: String,
    passed: bool,
    outcome: String,
    error: Option<String>,
}

fn main() {
    // Paths are resolved relative to this crate so the harness runs from any checkout location.
    let manifest_dir = std::path::Path::new(env!("CARGO_MANIFEST_DIR"));
    let raw = fs::read_to_string(manifest_dir.join("../receipts/edgenet_sample.json"))
        .expect("read receipts/edgenet_sample.json");
    let v: Value = serde_json::from_str(&raw).expect("parse json");

    let primary = &v["primarySample"];
    let slot = primary["slot"].as_u64().unwrap();
    let long_sig = primary["signatures0"].as_str().unwrap();
    let short_sig = primary["txidShortSig"].as_str().unwrap();
    let raw_tx_b64 = primary["rawTxBase64"].as_str().unwrap();
    let raw_tx_bytes = base64::engine::general_purpose::STANDARD
        .decode(raw_tx_b64)
        .expect("decode raw tx base64");

    let mut results: Vec<TestResult> = Vec::new();

    // 1. solana_signature::Signature::from_str on 5,099-char signatures[0]
    match Signature::from_str(long_sig) {
        Ok(s) => results.push(TestResult {
            id: "rust_solana_signature_from_str_long".into(),
            crate_name: "solana-signature 3.6.0".into(),
            target: "signatures[0] (5,099 chars, 3,734 B)".into(),
            passed: true,
            outcome: format!("Parsed: {}", s),
            error: None,
        }),
        Err(e) => results.push(TestResult {
            id: "rust_solana_signature_from_str_long".into(),
            crate_name: "solana-signature 3.6.0".into(),
            target: "signatures[0] (5,099 chars, 3,734 B)".into(),
            passed: false,
            outcome: "REJECTED".into(),
            error: Some(format!("{:?} ({})", e, e)),
        }),
    }

    // 2. solana_signature::Signature::from_str on 87-char txid (control)
    match Signature::from_str(short_sig) {
        Ok(s) => results.push(TestResult {
            id: "rust_solana_signature_from_str_short_control".into(),
            crate_name: "solana-signature 3.6.0".into(),
            target: "transactionDetails:signatures txid (87 chars, 64 B)".into(),
            passed: true,
            outcome: format!("Parsed 64-byte Signature (len={})", s.as_ref().len()),
            error: None,
        }),
        Err(e) => results.push(TestResult {
            id: "rust_solana_signature_from_str_short_control".into(),
            crate_name: "solana-signature 3.6.0".into(),
            target: "transactionDetails:signatures txid (87 chars, 64 B)".into(),
            passed: false,
            outcome: "REJECTED".into(),
            error: Some(format!("{:?} ({})", e, e)),
        }),
    }

    // 3. Fixed [u8; 64] bs58 decoder (standard Yellowstone / indexer buffer)
    let mut fixed_buf = [0u8; 64];
    match bs58::decode(long_sig).onto(&mut fixed_buf) {
        Ok(n) => results.push(TestResult {
            id: "rust_bs58_fixed_64_long".into(),
            crate_name: "bs58 0.5.1".into(),
            target: "bs58::decode(signatures[0]).onto(&mut [0u8; 64])".into(),
            passed: true,
            outcome: format!("Decoded {} bytes", n),
            error: None,
        }),
        Err(e) => results.push(TestResult {
            id: "rust_bs58_fixed_64_long".into(),
            crate_name: "bs58 0.5.1".into(),
            target: "bs58::decode(signatures[0]).onto(&mut [0u8; 64])".into(),
            passed: false,
            outcome: "REJECTED".into(),
            error: Some(format!("{:?} ({})", e, e)),
        }),
    }

    // 4. Dynamic bs58::decode().into_vec() measurement
    match bs58::decode(long_sig).into_vec() {
        Ok(bytes) => results.push(TestResult {
            id: "rust_bs58_vec_measure_long".into(),
            crate_name: "bs58 0.5.1".into(),
            target: "bs58::decode(signatures[0]).into_vec()".into(),
            passed: true,
            outcome: format!(
                "Decoded {} bytes (58.34x larger than 64 B; first byte 0x{:02x})",
                bytes.len(),
                bytes[0]
            ),
            error: None,
        }),
        Err(e) => results.push(TestResult {
            id: "rust_bs58_vec_measure_long".into(),
            crate_name: "bs58 0.5.1".into(),
            target: "bs58::decode(signatures[0]).into_vec()".into(),
            passed: false,
            outcome: "REJECTED".into(),
            error: Some(format!("{:?}", e)),
        }),
    }

    // 5. bincode::deserialize::<VersionedTransaction> on raw 0x82 wire bytes
    match bincode::deserialize::<VersionedTransaction>(&raw_tx_bytes) {
        Ok(tx) => results.push(TestResult {
            id: "rust_bincode_versioned_tx_raw".into(),
            crate_name: "solana-transaction 4.3.0 + bincode 1.3.3".into(),
            target: format!(
                "raw TxV2 wire bytes ({} B, prefix 0x{:02x}, slot {})",
                raw_tx_bytes.len(),
                raw_tx_bytes[0],
                slot
            ),
            passed: true,
            outcome: format!("Deserialized {} sigs", tx.signatures.len()),
            error: None,
        }),
        Err(e) => results.push(TestResult {
            id: "rust_bincode_versioned_tx_raw".into(),
            crate_name: "solana-transaction 4.3.0 + bincode 1.3.3".into(),
            target: format!(
                "raw TxV2 wire bytes ({} B, prefix 0x{:02x}, slot {})",
                raw_tx_bytes.len(),
                raw_tx_bytes[0],
                slot
            ),
            passed: false,
            outcome: "REJECTED".into(),
            error: Some(format!("{}", e)),
        }),
    }

    let out = serde_json::to_string_pretty(&results).unwrap();
    fs::write(manifest_dir.join("rust_results.json"), &out)
        .expect("write rust_results.json");
    println!("{}", out);
}
