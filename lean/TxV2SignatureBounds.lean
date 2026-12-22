/-!
# Edgenet TxV2 Signature & Base58 Wire-Bound Specification

Formal verification of:
1. Exact Base58 length bounds for 64-byte Ed25519 signatures (max 88 chars).
2. Exact lower/upper Base58 bounds for post-quantum signatures (FN-DSA-512,
   ML-DSA-44, SLH-DSA-SHA2-128s, and live Edgenet TxV2 signatures[0] at 3,734 B).
3. Strict disjointness theorems proving that every 64-byte fixed parser
   (solana-signature, bs58::decode into [u8; 64]) and every [64, 88]-char Base58
   schema (@solana/kit, Edgenet RPC getTransaction/getSignatureStatuses)
   unconditionally rejects every valid PQ / TxV2 signature payload.
4. Wire-format prefix failure theorem for raw Edgenet TxV2 (0x82 0x01 ..., 4,126 B)
   under legacy compact-u16 VersionedTransaction decoders.

Zero sorry, zero custom axioms.
-/

namespace TxV2SignatureBounds

/-- Byte sizes of classical and post-quantum signature payloads. -/
def ED25519_SIG_BYTES : Nat := 64
def FNDSA512_SIG_BYTES : Nat := 666
def MLDSA44_SIG_BYTES : Nat := 2420
def MLDSA44_PK_BYTES : Nat := 1312
def EDGENET_TXV2_SIG0_BYTES : Nat := 3734   -- Directly measured on Edgenet slot 2118255
def SLHDSA128S_SIG_BYTES : Nat := 7856

/-- Classical Solana SDK / RPC Base58 signature string bounds. -/
def KIT_MIN_BASE58_LEN : Nat := 64
def KIT_MAX_BASE58_LEN : Nat := 88

/-- Directly measured live Edgenet TxV2 sample constants (slot 2118255). -/
def EDGENET_TXV2_SIG0_BASE58_LEN : Nat := 5099
def EDGENET_TXV2_RAW_BYTES : Nat := 4126
def EDGENET_TXV2_FIRST_BYTE : Nat := 0x82
def EDGENET_TXV2_SECOND_BYTE : Nat := 0x01

/-- Model of a fixed 64-byte signature parser (solana-signature, [u8; 64] bs58). -/
def fixed64ParserAccepts (decodedBytes : Nat) : Prop :=
  decodedBytes = ED25519_SIG_BYTES

/-- Model of a Base58 [64, 88] signature schema validator (@solana/kit). -/
def base58SchemaAccepts (base58Len : Nat) : Prop :=
  KIT_MIN_BASE58_LEN <= base58Len ∧ base58Len <= KIT_MAX_BASE58_LEN

/--
Relation between a non-zero leading-byte payload of length n bytes (value v)
and its Base58 encoding length L:
  256^(n - 1) <= v < 256^n  and  58^(L - 1) <= v < 58^L.
-/
def ValidBase58Encoding (n v L : Nat) : Prop :=
  n >= 1 ∧ L >= 1 ∧
  256 ^ (n - 1) <= v ∧ v < 256 ^ n ∧
  58 ^ (L - 1) <= v ∧ v < 58 ^ L

/-! ### Part 1: Exact Ed25519 64-Byte Base58 Bound (Tight Max = 88) -/

/-- 256^64 < 58^88: every 64-byte integer fits in at most 88 Base58 digits. -/
theorem pow256_64_lt_pow58_88 : 256 ^ 64 < 58 ^ 88 := by decide

/-- 58^87 < 256^64: 87 Base58 digits cannot cover all 64-byte signatures. -/
theorem pow58_87_lt_pow256_64 : 58 ^ 87 < 256 ^ 64 := by decide

/-- Tight upper bound: any 64-byte non-zero-lead signature has Base58 length <= 88. -/
theorem ed25519_base58_len_le_88 {v L : Nat}
    (h : ValidBase58Encoding ED25519_SIG_BYTES v L) : L <= 88 := by
  rcases h with ⟨_, _, _, hv_hi, h58_lo, _⟩
  apply Nat.le_of_not_lt
  intro hgt
  have h88 : 88 <= L - 1 := by omega
  have hpow : 58 ^ 88 <= 58 ^ (L - 1) := Nat.pow_le_pow_right (by omega) h88
  have hlt : 256 ^ 64 < 58 ^ 88 := pow256_64_lt_pow58_88
  have hv : 256 ^ 64 < v := Nat.lt_of_lt_of_le hlt (Nat.le_trans hpow h58_lo)
  exact Nat.lt_irrefl _ (Nat.lt_trans hv hv_hi)

/-! ### Part 2: Rational Power Convergents for Arbitrary PQ Payload Lengths -/

/-- Lower-bound convergent: 58^101 < 256^74 (101/74 = 1.36486 < log_58(256) = 1.36566). -/
theorem pow58_101_lt_pow256_74 : 58 ^ 101 < 256 ^ 74 := by decide

/-- Upper-bound convergent: 256^41 < 58^56 (56/41 = 1.36585 > log_58(256) = 1.36566). -/
theorem pow256_41_lt_pow58_56 : 256 ^ 41 < 58 ^ 56 := by decide

/-- General lower bound lifted from 58^101 < 256^74 for any block count k >= 1. -/
theorem pow58_lower_scaled (k : Nat) (hk : 1 <= k) :
    58 ^ (101 * k) < 256 ^ (74 * k) := by
  rw [Nat.pow_mul, Nat.pow_mul]
  exact Nat.pow_lt_pow_left pow58_101_lt_pow256_74 (by omega)

/-- General upper bound lifted from 256^41 < 58^56 for any block count k >= 1. -/
theorem pow256_upper_scaled (k : Nat) (hk : 1 <= k) :
    256 ^ (41 * k) < 58 ^ (56 * k) := by
  rw [Nat.pow_mul, Nat.pow_mul]
  exact Nat.pow_lt_pow_left pow256_41_lt_pow58_56 (by omega)

/-- If 58^m < 256^(n-1), then any valid Base58 encoding of an n-byte payload has L >= m + 1. -/
theorem base58_len_lower_of_pow {n v L m : Nat}
    (h : ValidBase58Encoding n v L) (hp : 58 ^ m < 256 ^ (n - 1)) : m + 1 <= L := by
  rcases h with ⟨_, _, hv_lo, _, _, h58_hi⟩
  apply Nat.le_of_not_lt
  intro hlt
  have hle : L <= m := by omega
  have hpow : 58 ^ L <= 58 ^ m := Nat.pow_le_pow_right (by omega) hle
  have hv : 58 ^ L < v := Nat.lt_of_lt_of_le (Nat.lt_of_le_of_lt hpow hp) hv_lo
  exact Nat.lt_irrefl _ (Nat.lt_trans h58_hi hv)

/-- If 256^n < 58^m, then any valid Base58 encoding of an n-byte payload has L <= m. -/
theorem base58_len_upper_of_pow {n v L m : Nat}
    (h : ValidBase58Encoding n v L) (hp : 256 ^ n < 58 ^ m) : L <= m := by
  rcases h with ⟨_, _, _, hv_hi, h58_lo, _⟩
  apply Nat.le_of_not_lt
  intro hgt
  have hle : m <= L - 1 := by omega
  have hpow : 58 ^ m <= 58 ^ (L - 1) := Nat.pow_le_pow_right (by omega) hle
  have hv : 256 ^ n < v := Nat.lt_of_lt_of_le hp (Nat.le_trans hpow h58_lo)
  exact Nat.lt_irrefl _ (Nat.lt_trans hv hv_hi)

/-! ### Part 3: Live Edgenet TxV2 (3,734 B) and PQ Signature Base58 Bounds -/

/--
Every 3,734-byte Edgenet TxV2 signatures[0] payload with non-zero leading byte
(e.g., 0x01) encodes to at least 5,051 Base58 characters (and at most 5,152).
Directly measured on live Edgenet slot 2118255: 5,099 chars.
-/
theorem edgenet_txv2_sig0_base58_lower {v L : Nat}
    (h : ValidBase58Encoding EDGENET_TXV2_SIG0_BYTES v L) : 5051 <= L := by
  have h1 : 58 ^ (101 * 50) < 256 ^ (74 * 50) := pow58_lower_scaled 50 (by omega)
  have hexp : 74 * 50 <= EDGENET_TXV2_SIG0_BYTES - 1 := by
    unfold EDGENET_TXV2_SIG0_BYTES; omega
  have h2 : 256 ^ (74 * 50) <= 256 ^ (EDGENET_TXV2_SIG0_BYTES - 1) :=
    Nat.pow_le_pow_right (by omega) hexp
  exact base58_len_lower_of_pow h (Nat.lt_of_lt_of_le h1 h2)

theorem edgenet_txv2_sig0_base58_upper {v L : Nat}
    (h : ValidBase58Encoding EDGENET_TXV2_SIG0_BYTES v L) : L <= 5152 := by
  have hexp : EDGENET_TXV2_SIG0_BYTES <= 41 * 92 := by
    unfold EDGENET_TXV2_SIG0_BYTES; omega
  have h1 : 256 ^ EDGENET_TXV2_SIG0_BYTES <= 256 ^ (41 * 92) :=
    Nat.pow_le_pow_right (by omega) hexp
  have h2 : 256 ^ (41 * 92) < 58 ^ (56 * 92) := pow256_upper_scaled 92 (by omega)
  exact base58_len_upper_of_pow h (Nat.lt_of_le_of_lt h1 h2)

/-- Raw ML-DSA-44 signature (2,420 B) encodes to at least 3,233 Base58 characters. -/
theorem mldsa44_sig_base58_lower {v L : Nat}
    (h : ValidBase58Encoding MLDSA44_SIG_BYTES v L) : 3233 <= L := by
  have h1 : 58 ^ (101 * 32) < 256 ^ (74 * 32) := pow58_lower_scaled 32 (by omega)
  have hexp : 74 * 32 <= MLDSA44_SIG_BYTES - 1 := by
    unfold MLDSA44_SIG_BYTES; omega
  have h2 : 256 ^ (74 * 32) <= 256 ^ (MLDSA44_SIG_BYTES - 1) :=
    Nat.pow_le_pow_right (by omega) hexp
  exact base58_len_lower_of_pow h (Nat.lt_of_lt_of_le h1 h2)

/-- Raw FN-DSA-512 signature (666 B) encodes to at least 809 Base58 characters. -/
theorem fndsa512_sig_base58_lower {v L : Nat}
    (h : ValidBase58Encoding FNDSA512_SIG_BYTES v L) : 809 <= L := by
  have h1 : 58 ^ (101 * 8) < 256 ^ (74 * 8) := pow58_lower_scaled 8 (by omega)
  have hexp : 74 * 8 <= FNDSA512_SIG_BYTES - 1 := by
    unfold FNDSA512_SIG_BYTES; omega
  have h2 : 256 ^ (74 * 8) <= 256 ^ (FNDSA512_SIG_BYTES - 1) :=
    Nat.pow_le_pow_right (by omega) hexp
  exact base58_len_lower_of_pow h (Nat.lt_of_lt_of_le h1 h2)

/-- Raw SLH-DSA-SHA2-128s signature (7,856 B) encodes to at least 10,707 Base58 characters. -/
theorem slhdsa128s_sig_base58_lower {v L : Nat}
    (h : ValidBase58Encoding SLHDSA128S_SIG_BYTES v L) : 10707 <= L := by
  have h1 : 58 ^ (101 * 106) < 256 ^ (74 * 106) := pow58_lower_scaled 106 (by omega)
  have hexp : 74 * 106 <= SLHDSA128S_SIG_BYTES - 1 := by
    unfold SLHDSA128S_SIG_BYTES; omega
  have h2 : 256 ^ (74 * 106) <= 256 ^ (SLHDSA128S_SIG_BYTES - 1) :=
    Nat.pow_le_pow_right (by omega) hexp
  exact base58_len_lower_of_pow h (Nat.lt_of_lt_of_le h1 h2)

/-! ### Part 4: Strict Disjointness & Unconditional Rejection Theorems -/

/-- Any fixed 64-byte parser rejects every signature payload with byteLen > 64. -/
theorem fixed64_rejects_any_gt_64 {n : Nat} (hn : n > ED25519_SIG_BYTES) :
    ¬ fixed64ParserAccepts n := by
  unfold fixed64ParserAccepts
  omega

/-- Fixed 64-byte parsers unconditionally reject Edgenet TxV2, ML-DSA-44, FN-DSA-512, and SLH-DSA-128s. -/
theorem fixed64_rejects_all_pq_schemes :
    ¬ fixed64ParserAccepts EDGENET_TXV2_SIG0_BYTES ∧
    ¬ fixed64ParserAccepts MLDSA44_SIG_BYTES ∧
    ¬ fixed64ParserAccepts FNDSA512_SIG_BYTES ∧
    ¬ fixed64ParserAccepts SLHDSA128S_SIG_BYTES := by
  refine ⟨?_, ?_, ?_, ?_⟩ <;> exact fixed64_rejects_any_gt_64 (by decide)

/--
Any Base58 schema capping signature length at 88 chars (@solana/kit [64, 88],
solana-signature WrongSize) unconditionally rejects every valid 3,734-byte
Edgenet TxV2 signatures[0] string.
-/
theorem base58_88_cap_rejects_edgenet_txv2 {v L : Nat}
    (h : ValidBase58Encoding EDGENET_TXV2_SIG0_BYTES v L) :
    ¬ base58SchemaAccepts L := by
  have hlo : 5051 <= L := edgenet_txv2_sig0_base58_lower h
  unfold base58SchemaAccepts KIT_MAX_BASE58_LEN
  omega

/--
Any Base58 schema capping signature length at 88 chars unconditionally rejects
every valid FN-DSA-512, ML-DSA-44, and SLH-DSA-SHA2-128s signature.
-/
theorem base58_88_cap_rejects_mldsa44 {v L : Nat}
    (h : ValidBase58Encoding MLDSA44_SIG_BYTES v L) :
    ¬ base58SchemaAccepts L := by
  have hlo : 3233 <= L := mldsa44_sig_base58_lower h
  unfold base58SchemaAccepts KIT_MAX_BASE58_LEN
  omega

theorem base58_88_cap_rejects_fndsa512 {v L : Nat}
    (h : ValidBase58Encoding FNDSA512_SIG_BYTES v L) :
    ¬ base58SchemaAccepts L := by
  have hlo : 809 <= L := fndsa512_sig_base58_lower h
  unfold base58SchemaAccepts KIT_MAX_BASE58_LEN
  omega

theorem base58_88_cap_rejects_slhdsa128s {v L : Nat}
    (h : ValidBase58Encoding SLHDSA128S_SIG_BYTES v L) :
    ¬ base58SchemaAccepts L := by
  have hlo : 10707 <= L := slhdsa128s_sig_base58_lower h
  unfold base58SchemaAccepts KIT_MAX_BASE58_LEN
  omega

/-- Directly measured live Edgenet signatures[0] (5,099 chars) exceeds the 88-char cap by 5,011 chars. -/
theorem edgenet_measured_5099_exceeds_cap :
    EDGENET_TXV2_SIG0_BASE58_LEN > KIT_MAX_BASE58_LEN ∧
    EDGENET_TXV2_SIG0_BASE58_LEN - KIT_MAX_BASE58_LEN = 5011 := by
  decide

/-! ### Part 5: Legacy Compact-u16 Wire Deserializer Failure on Raw 0x82 TxV2 -/

/-- Decode a 2-byte Solana compact-u16 prefix (b0, b1) when b0 >= 0x80 and b1 < 0x80. -/
def compactU16TwoByte (b0 b1 : Nat) : Nat :=
  (b0 % 128) + 128 * b1

/--
Legacy VersionedTransaction / @solana/web3.js deserializers read the first wire
bytes (0x82 0x01) of a live Edgenet TxV2 transaction as a compact-u16 count of
130 classical 64-byte signatures, requiring 8,320 bytes of signature data alone,
which strictly exceeds the 4,126-byte wire transaction and triggers EOF.
-/
theorem legacy_compact_u16_0x82_0x01_eof :
    let claimedSigs := compactU16TwoByte EDGENET_TXV2_FIRST_BYTE EDGENET_TXV2_SECOND_BYTE
    claimedSigs = 130 ∧
    claimedSigs * ED25519_SIG_BYTES = 8320 ∧
    claimedSigs * ED25519_SIG_BYTES > EDGENET_TXV2_RAW_BYTES := by
  decide

end TxV2SignatureBounds
