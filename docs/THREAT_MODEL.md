# LockLeaf Threat Model

This document describes the security boundaries, assumptions, protections, and explicit non-goals of **LockLeaf** (Android).

---

## 1. Security Goals & What LockLeaf Protects Against

1. **Offline Database Theft (At-Rest Confidentiality & Integrity):**
   - All vault entries (`title`, `username`, `password`, `url`, `notes`, `totpSecret`, metadata) are serialized and encrypted client-side using **XChaCha20-Poly1305** (24-byte random nonce, 16-byte Poly1305 MAC) with a random 256-bit Data Encryption Key (DEK).
   - Associated Authenticated Data (AAD) binds every encrypted record to its `vaultId` and `entryId`, preventing record-swapping or cross-vault replay.
   - SQLite runs with `PRAGMA secure_delete = ON` to overwrite deleted pages, and `android:allowBackup="false"` prevents ADB/cloud OS backups from copying the database.

2. **Offline Brute-Force Attacks Against the Master Password:**
   - The vault DEK is wrapped using a key derived from the master password via **Argon2id** (`64 MiB` memory, `3` iterations, `4` lanes, `32`-byte salt) followed by **HKDF-SHA256** domain separation.
   - KDF parameters are stored per-vault in `vault_metadata` so future devices can unlock existing vaults and parameters can be tuned without breaking backward compatibility.

3. **Online Guessing / UI Brute-Force:**
   - `LoginRateLimiter` enforces exponential cooldowns after 5 consecutive failed unlock attempts (starting at 60 seconds up to 15 minutes).

4. **Visual Eavesdropping & Clipboard Snooping:**
   - `MainActivity` sets `WindowManager.LayoutParams.FLAG_SECURE` by default from launch, blocking OS screenshots, screen recording, and recents-switcher thumbnails.
   - `PrivacyShieldOverlay` covers the UI when backgrounded/inactive.
   - `SecureClipboardService` clears copied secrets after 30 seconds.

5. **Tampered Backups & Restore Integrity:**
   - `.llbak` backups are encrypted with Argon2id + HKDF + XChaCha20-Poly1305 and authenticated with AAD (`lockleaf:backup:v1:<vaultId>`). Any bit flip in the ciphertext, nonce, or MAC causes decryption to fail before modifying the vault.

---

## 2. Explicit Limitations & What LockLeaf Does NOT Protect Against

1. **Biometric Unlock Architecture & Rooted-Device Implication:**
   - **Important:** LockLeaf's biometric quick-unlock is a **UI gate** (`local_auth`) over a 256-bit Key Encryption Key (KEK) stored in `flutter_secure_storage` (`encryptedSharedPreferences: true`), **not** a hardware-bound Android Keystore key gated by per-use biometric `CryptoObject` user authentication (`setUserAuthenticationRequired`).
   - **Rooted-device implication:** On a rooted Android device (or a device with unlocked bootloader / ADB root), an attacker with root privileges can inspect app-private `EncryptedSharedPreferences`, hook `local_auth` via Frida/Xposed, or dump live memory while the vault is unlocked. Do **not** use LockLeaf on a rooted or compromised device.

2. **Compromised Host OS / Malware:**
   - If the device has malicious accessibility services, keyboard loggers, or OS-level malware, LockLeaf cannot prevent keystroke capture or screen/memory inspection while the vault is unlocked.

3. **Memory Forensics on Managed Runtimes:**
   - LockLeaf explicitly zeroes `Uint8List` key/password buffers via `SecureMemory.wipeBytes()` and destroys `SecretKeyData` instances on lock. However, Dart `String` objects are immutable and garbage-collected; while minimized by `SecretTextField` and immediate UTF-8 conversion + wiping, short-lived `String` copies may remain in heap until GC runs.

4. **Irrecoverable Data Loss:**
   - There is **no password reset** in a zero-knowledge design. If you forget your master password **and** lose your emergency recovery key, your vault cannot be recovered.

5. **No Independent Security Audit:**
   - LockLeaf has **not** undergone an independent third-party cryptographic or penetration-testing audit.

6. **Offline-Only / No Network Access in This Release:**
   - The app has **no network access in this release** (`INTERNET` and `ACCESS_NETWORK_STATE` permissions are removed from `AndroidManifest.xml`). Cloud sync is experimental and hidden in the UI.

---

## 3. Benchmarking Argon2id Unlock Time

Argon2id runs in a background Dart `Isolate.run()` using pure-Dart `package:cryptography` with default parameters (`64 MiB` memory, `3` iterations, `4` lanes). Unlock latency varies significantly by CPU speed:

1. Connect a target physical Android device (especially a low-end/mid-range test device) via USB debugging.
2. Run a profile build (never benchmark KDF in debug mode, as JIT overhead skews results by 5–10x):
   ```bash
   flutter run --profile
   ```
3. Time the `unlockVault()` call on the device (typically 0.5s–2.5s on modern ARM64 phones, longer on older `armeabi-v7a` devices).
4. Stored `KdfParams` in `vault_metadata` remain backward compatible across versions.
