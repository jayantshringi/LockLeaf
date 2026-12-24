<div align="center">

<img src="assets/lockleaf-icon.png" alt="LockLeaf logo" width="96" height="96">

# LockLeaf

**A private, zero-knowledge password manager for Android.**
Your vault is encrypted on your device. Your master password never leaves it.

[![CI](https://github.com/jayantshringi/LockLeaf/actions/workflows/ci.yml/badge.svg)](https://github.com/jayantshringi/LockLeaf/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/jayantshringi/LockLeaf?include_prereleases)](https://github.com/jayantshringi/LockLeaf/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-green.svg)](LICENSE)
[![Android 7.0+](https://img.shields.io/badge/Android-7.0%2B-3DDC84?logo=android&logoColor=white)](#download--install)

</div>

## Screenshots

<p align="center">
  <img src="docs/screenshots/unlock-dark.jpg" alt="Unlock screen (Dark)" width="22%">
  <img src="docs/screenshots/vault-list-dark.jpg" alt="Vault list (Dark)" width="22%">
  <img src="docs/screenshots/entry-detail-totp.jpg" alt="Entry detail with live TOTP" width="22%">
  <img src="docs/screenshots/edit-entry.jpg" alt="Edit entry with strength meter" width="22%">
</p>
<p align="center">
  <img src="docs/screenshots/security-tools-dark.jpg" alt="Security tools" width="22%">
  <img src="docs/screenshots/device-security-dark.jpg" alt="Device security settings" width="22%">
  <img src="docs/screenshots/unlock-light.jpg" alt="Unlock screen (Light)" width="22%">
  <img src="docs/screenshots/vault-list-light.jpg" alt="Vault list (Light)" width="22%">
</p>

> *Note: Screenshots above use synthetic demo data and were captured from a local debug build with screenshot blocking disabled.*

## Features

- 🔐 **Encrypted vault:** logins, cards, secure notes and identities, encrypted on-device.
- ⚡ **Biometric unlock:** fingerprint or face unlock, with master-password fallback.
- 🕒 **Built-in authenticator:** TOTP codes (SHA-1/256/512) with `otpauth://` import.
- 🎲 **Generators and audit:** random passwords, offline Diceware passphrases, and a local weak/reused-password check. Nothing is sent anywhere.
- 💾 **Encrypted backups:** portable `.llbak` files, plus an offline recovery key.
- 🔄 **Cloud sync (experimental / not available in UI):** the app has no network access in this release (`INTERNET` permission is removed). Client-side sync code exists, but no hosted backend is available and sync is hidden.
- 🛡️ **Privacy protections:** auto-lock, clipboard auto-clear after 30 s, screenshot and task-switcher blocking, and login lockout after repeated failures.

## Download & Install

1. Open the [**latest release**](https://github.com/jayantshringi/LockLeaf/releases/latest).
2. Download the APK for your phone. Choose **`arm64-v8a`** for almost every modern device. Use `armeabi-v7a` only for older 32-bit phones.
3. Open the file and, if Android asks, allow installs from your browser or file manager.
4. Launch LockLeaf and create your master password.

**Requirements:** Android 7.0 or later. To update, install the newer APK over the old one; your data is kept.

> LockLeaf is distributed only through GitHub Releases, not the Play Store, so Android or Play Protect may show an "unknown source" notice. That is expected for apps installed this way.

<details>
<summary><b>Advanced: verify your download</b></summary>

<br>

Every release includes a `SHA256SUMS.txt` file and lists the signing certificate's SHA-256 fingerprint in its release notes.

```bash
# 1. Check the file hasn't been altered
sha256sum -c SHA256SUMS.txt

# 2. Check who signed it (requires Android SDK build-tools)
apksigner verify --print-certs LockLeaf-<tag>-arm64-v8a.apk
```

The certificate SHA-256 printed in step 2 must match the fingerprint below (and in the release notes):

```text
6F:A6:4A:90:75:E7:27:2E:3C:48:ED:1F:ED:E1:8D:D0:C8:44:C4:4A:79:AE:DD:00:82:67:E8:E1:79:EA:BA:0A
```

To get update notifications, you can track this repository with [Obtainium](https://github.com/ImranR98/Obtainium).

</details>

## Updating

> **Before updating:** Export an encrypted `.llbak` backup (**Tools → Export Encrypted Backup**) and keep your master password and recovery key safe.

1. Download the newer APK for your device (`arm64-v8a` for most modern phones) and `SHA256SUMS.txt` from [**Releases**](https://github.com/jayantshringi/LockLeaf/releases).
2. Verify the download checksum and signing certificate (see **Advanced: verify your download** above — every official release is signed with the same certificate).
3. Tap the new APK and choose **Update** to install it **over** the existing app. **Do not uninstall LockLeaf first**, or Android will erase your local encrypted vault.
4. **Automatic update tracking (Obtainium):** Add `https://github.com/jayantshringi/LockLeaf` in [Obtainium](https://github.com/ImranR98/Obtainium) (enable pre-releases while testing `0.1.0-beta.*` builds).

## Feedback & Beta Testing

LockLeaf is currently in **public beta**. If you are testing on a real device, please check:

- [ ] Install the signed APK and verify it opens cleanly
- [ ] Create a vault and record your emergency recovery key
- [ ] Add, view, edit, and search entries (including a 2FA TOTP entry)
- [ ] Lock and unlock using both your master password and biometrics
- [ ] Export an encrypted `.llbak` backup and test restoring it
- [ ] Update over an older beta APK without uninstalling and confirm your vault survives

Found a bug or UX snag? Open a [Bug Report](https://github.com/jayantshringi/LockLeaf/issues/new?template=bug_report.yml), request a feature via [Feature Request](https://github.com/jayantshringi/LockLeaf/issues/new?template=feature_request.yml), or share device/unlock-speed feedback in Discussions.

## Security

- **Key derivation:** Argon2id (64 MiB memory, 3 iterations, 4 lanes) turns your master password into the vault key on your device.
- **Encryption:** authenticated encryption with **XChaCha20-Poly1305** (default) or **AES-256-GCM**, with a fresh random nonce for every item.
- **Key storage:** biometric unlock is a UI gate over a key held in `flutter_secure_storage` (`EncryptedSharedPreferences`). See [docs/THREAT_MODEL.md](docs/THREAT_MODEL.md) for details and rooted-device implications.
- **Cloud sync (experimental / not available):** client-side sync engine only; hidden in UI for this release.
- **No custom crypto:** all primitives come from the [`cryptography`](https://pub.dev/packages/cryptography) package.

<details>
<summary><b>How it works</b></summary>

```text
Master password
   └─ Argon2id (salt) ─► Master key
                           ├─ HKDF ─► vault & sync subkeys ─► AEAD encryption ─► encrypted SQLite
                           └─ Wrapping key ─► flutter_secure_storage (biometric prompt gate)

Sync (experimental / hidden in UI): encrypted records only
```

</details>

### Limitations

- **Not independently audited.** LockLeaf uses well-established algorithms through vetted libraries, but no third-party firm has reviewed the code. Please review it yourself before trusting it with critical accounts.
- **A compromised phone is not protected.** Malware, root access or a keylogger can capture your master password or decrypted data. Memory clearing is best-effort and cannot be guaranteed in Dart.
- **No password reset / no recovery without your credentials.** There is no password reset in a zero-knowledge design. If you lose both your master password and your recovery key, your vault data is permanently unrecoverable.

See [docs/THREAT_MODEL.md](docs/THREAT_MODEL.md) for the full threat model and security assumptions. Found a vulnerability? Please report it privately. See [SECURITY.md](SECURITY.md).

## Known Limitations & Roadmap

- [x] Core cryptography (Argon2id KDF in background isolate, HKDF-SHA256, XChaCha20-Poly1305 AEAD, memory wiping)
- [x] Encrypted SQLite vault storage (`PRAGMA secure_delete = ON`, `v1 → v2` migration, `beta.1` compatibility tests)
- [x] Master password setup, strength meter, unlock, re-key, and recovery key reset
- [x] Device security (biometric prompt gate, auto-lock, 30s clipboard clear, `FLAG_SECURE`, rate limiting)
- [x] Security tools (password generator, Diceware passphrase generator, password health check, TOTP 2FA)
- [x] Encrypted `.llbak` backup export and restore
- [ ] CSV import from other password managers *(planned)*
- [ ] Android Autofill Framework service *(planned)*
- [ ] Persisted "allow screenshots" preference across restarts *(planned; currently resets to blocked on launch)*
- [ ] Hardware-bound Android Keystore biometric key (`setUserAuthenticationRequired`; see [design note](docs/design/biometric-hardware-binding.md)) *(planned)*
- [ ] Optional encrypted cloud sync *(experimental client code only; no hosted backend, hidden in UI)*
- [ ] iOS release *(on hold)*

## Contributing

Contributions are welcome. Developer setup, build instructions and coding rules are in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Released under the [MIT License](LICENSE).
