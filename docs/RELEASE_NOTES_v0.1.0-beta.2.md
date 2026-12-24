# LockLeaf `v0.1.0-beta.2` (Pre-release Draft)

> *Draft release notes — not yet published.*

This second public beta focuses on compatibility verification, UX polish, unlock-latency observability, and accurate security documentation ahead of `v1.0.0`.

## What's New in `v0.1.0-beta.2`
- **Backup Restore TOTP Fix:** `v0.1.0-beta.1` backup restores (`restoreBackup` and `restoreToNewVault`) previously dropped `totpSecret` (2FA keys) and regenerated entry IDs/timestamps when recreating entries. This is now fixed — all `VaultEntry` fields (including `totpSecret`, `id`, timestamps, category, and favorite status) are preserved. Existing `.llbak` files exported from `beta.1` already contain `totpSecret`, so restoring them in `beta.2` recovers 2FA codes cleanly. *If you previously restored a backup on `beta.1`, please verify your 2FA entries (or re-restore your `.llbak` file in `beta.2`).*
- **Readable Timestamps:** Entry Detail now displays `Updated` timestamps in your local date/time (e.g., `Dec 4, 2026, 21:48`) instead of raw UTC ISO-8601 strings.
- **Accurate Biometric Disclosure:** Updated Device Security copy and docs to clearly explain that biometric unlock is a prompt gate over a wrapping key stored via `flutter_secure_storage` (`EncryptedSharedPreferences`), with a hardware-binding design note added in `docs/design/biometric-hardware-binding.md`.
- **Unlock Benchmarking (Debug / Profile Builds Only):** Non-release builds log Argon2id derivation time (ms and non-secret parameters) to help measure latency on low-end devices; release builds emit no performance logs.
- **`beta.1` Upgrade Guard Tests:** Added automated compatibility tests verifying real `v0.1.0-beta.1` SQLite vaults and `.llbak` backups unlock, decrypt, re-key, and restore cleanly in `beta.2`.

## Requirements & Architecture
- **Minimum Android Version:** Android 7.0 (API 24) or higher.
- **Network Access:** **None** (`INTERNET` and `ACCESS_NETWORK_STATE` permissions are removed; cloud sync is experimental and hidden).
- **Which APK to Pick:**
  - `LockLeaf-v0.1.0-beta.2-arm64-v8a.apk` — Recommended for almost all modern Android phones.
  - `LockLeaf-v0.1.0-beta.2-armeabi-v7a.apk` — Older 32-bit Android phones.
  - `LockLeaf-v0.1.0-beta.2-x86_64.apk` — Emulators / x86_64 devices.

## Updating from `v0.1.0-beta.1`
1. Export a `.llbak` backup (**Tools → Export Encrypted Backup**) before updating.
2. Download `LockLeaf-v0.1.0-beta.2-arm64-v8a.apk` and `SHA256SUMS.txt`.
3. Verify checksum (`sha256sum -c SHA256SUMS.txt`) and signing certificate (`apksigner verify --print-certs ...`) against the SHA-256 fingerprint (`6fa64a9075e7272e3c48ed1fede18dd0c844c44a79aedd008267e8e179eaba0a`).
4. Install the new APK **over** `v0.1.0-beta.1` without uninstalling so your encrypted vault is preserved.

## Known Limitations
- **Not independently audited** by a third-party security firm.
- Biometric unlock is a UI prompt gate over `flutter_secure_storage`, not a hardware-bound `CryptoObject` key (do not use on rooted devices).
- Screenshot blocking toggle resets to enabled on app restart.
- CSV import, Android Autofill service, and cloud sync are not included in this release.
- Zero-knowledge design: if you lose both your master password and your recovery key, your data cannot be recovered.
