# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0-beta.2] - 2026-12-24

### Fixed
- **Backup Restore (`BackupService`):** Fixed a bug where `v0.1.0-beta.1` backup restores (`restoreBackup` and `restoreToNewVault`) dropped `totpSecret` (2FA keys) and regenerated entry IDs/timestamps when recreating entries. Exported `.llbak` files from `beta.1` already include `totpSecret` inside the encrypted payload, so restoring an existing `beta.1` `.llbak` backup in `beta.2` recovers 2FA entries intact. Users who restored a backup on `beta.1` should verify their 2FA entries (or re-restore from their `.llbak` file on `beta.2`).
- **TOTP URI Parameters (`AddEditEntryScreen`):** Saving an `otpauth://` URI now preserves the full URI in `totpSecret` instead of stripping it to the bare Base32 secret, retaining non-default `digits`, `period`, and `algorithm` (`SHA1`/`SHA256`/`SHA512`) parameters while continuing to normalize plain Base32 secrets.
- **TOTP Detail Updates (`EntryDetailScreen`):** Replaced `late final TotpConfig _config` in `_TotpDetailCardState` with nullable state and stale-async/timer guards so updating, invalidating, or clearing an entry's TOTP secret re-parses cleanly without `LateInitializationError`.

### Added
- **Compatibility & Regression Testing:**
  - Added real `v0.1.0-beta.1` SQLite vault and `.llbak` backup compatibility fixtures and tests (`beta1_compatibility_test.dart`).
  - Added unit and widget tests for readable local timestamps and `.llbak` ciphertext tamper detection.
- **Performance Benchmarking (Debug / Profile Only):**
  - Added non-release (`!kReleaseMode`) Argon2id timing logs emitting only elapsed milliseconds and non-secret KDF parameters.
  - Added [`docs/BENCHMARKING.md`](docs/BENCHMARKING.md) guide for measuring unlock speed on physical Android devices.
- **Documentation & Beta Tooling:**
  - Added [`docs/design/biometric-hardware-binding.md`](docs/design/biometric-hardware-binding.md) design note for future Android Keystore `CryptoObject` binding.
  - Added Updating guide, beta tester checklist, and screenshots disclaimer to `README.md`.
  - Split bug report template fields for device model, Android version, and app version/ABI, and enabled Dependabot grouped minor/patch updates (ignoring major bumps for `flutter_secure_storage`, `local_auth`, and `cryptography`).

### Changed
- **UX:** Formatted the Entry Detail `Updated` timestamp in the device's local timezone (`MMM D, YYYY, HH:mm`) instead of raw ISO-8601 UTC.
- **Biometric Wording:** Updated Device Security settings copy, `README.md` architecture diagram, and docstrings to state accurately that biometric unlock is a prompt gate over a key stored via `flutter_secure_storage` (not a hardware-bound per-use Keystore key).

## [0.1.0-beta.1] - 2026-12-04

### Added
- **Zero-Knowledge Core:**
  - Client-side master key derivation using Argon2id (64 MiB memory, 3 iterations, 4 lanes, 256-bit derived key) executed in a background `Isolate.run()`.
  - Authenticated symmetric encryption (AEAD) with XChaCha20-Poly1305 and AES-256-GCM using unique CSPRNG nonces per record.
  - Subkey derivation via HKDF-SHA256 for segregated database and sync keys.
  - Sensitive byte zeroization in memory upon completion of cryptographic routines.
- **Vault Management:**
  - Full CRUD operations for logins, credit cards, secure notes, and identities.
  - Encrypted local SQLite persistence storing exclusively authenticated ciphertext envelopes.
  - Full-text search and category filtering over decrypted in-memory records.
- **Device Security & Biometrics:**
  - Biometric quick-unlock UI gate over an `EncryptedSharedPreferences` key via `flutter_secure_storage`.
  - Configurable idle auto-lock timer with lifecycle listening.
  - Anti-brute-force rate limiter with exponential lockout backoff (5 attempts, 60s to 15m).
  - Window security flags blocking screenshots and task-switcher previews.
  - Auto-clearing secure clipboard service (30-second countdown).
- **Authentication & Security Tools:**
  - Integrated RFC 6238 / RFC 4226 2FA TOTP authenticator with `otpauth://` URI support.
  - Offline Diceware passphrase generator and configurable CSPRNG password generator.
  - Local password health audit detecting weak, duplicate, or compromised passwords without network queries.
  - Password-protected encrypted backup export and import (`.llbak` archives).
  - Crockford Base32 emergency recovery key generation with Modulo-37 error-detection check character.
- **Offline-Only Distribution:**
  - Removed `INTERNET` and `ACCESS_NETWORK_STATE` permissions; app has zero network access in this beta release (Cloud Sync is experimental and hidden in the UI).
- **Release & Distribution Hardening:**
  - Automated GitHub Releases workflow building split-per-ABI APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`).
  - Cryptographic SLSA build provenance attestations via GitHub Actions.
  - Automatic `SHA256SUMS.txt` generation and verification.
  - Production keystore signature verification step with `apksigner`.

### Changed
- Explicitly elevated Android `minSdkVersion` to 24 (Android 7.0+) for consistency with modern dependencies.
- Updated sync transport to strictly reject plain HTTP connections (with exception only for local loopback in debug mode).
- Removed deprecated `android.permission.USE_FINGERPRINT` in favor of `USE_BIOMETRIC`.
- Replaced monolithic debug-signed release APK with per-ABI release builds.
