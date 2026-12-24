import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/errors/app_exception.dart';
import 'package:lockleaf/features/backup/domain/backup_service.dart';
import 'package:lockleaf/features/tools/domain/totp_generator.dart';
import 'package:lockleaf/features/vault/domain/vault_entry_category.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';

import '../vault/in_memory_vault_storage.dart';

void main() {
  late InMemoryVaultStorage storage;
  late VaultService vaultService;
  late BackupService backupService;

  const testMasterPassword = 'MasterPassword123!';
  const testBackupPassword = 'BackupPassword456!';
  const fastParams = KdfParams.testFast();

  setUp(() async {
    storage = InMemoryVaultStorage();
    vaultService = VaultService(storage: storage);
    backupService = BackupService();

    await vaultService.createVault(
      masterPassword: testMasterPassword,
      kdfParams: fastParams,
    );
  });

  tearDown(() {
    vaultService.lockVault();
  });

  group('BackupService', () {
    test('exports, inspects, and restores backup with fidelity', () async {
      await vaultService.createEntry(
        title: 'Work Email',
        username: 'alice@company.com',
        password: 'SuperSecretCompanyPassword1',
        url: 'https://mail.company.com',
        category: VaultEntryCategory.login,
      );
      await vaultService.createEntry(
        title: 'Safe Note',
        username: '',
        password: 'SecretPasscode',
        notes: 'Door code: 4321',
        category: VaultEntryCategory.secureNote,
      );

      final backupJson = await backupService.exportEncryptedBackup(
        vaultService: vaultService,
        backupPassword: testBackupPassword,
        notes: 'My Q4 Backup',
        kdfParams: fastParams,
      );

      // Inspect without password
      final header = backupService.inspectBackup(backupJson);
      expect(header.vaultId, equals(vaultService.activeVaultId));
      expect(header.entryCount, equals(2));
      expect(header.notes, equals('My Q4 Backup'));

      // Clean local entries and restore with overwrite
      final restored = await backupService.restoreBackup(
        backupJson: backupJson,
        backupPassword: testBackupPassword,
        vaultService: vaultService,
        overwriteExisting: true,
      );

      expect(restored.length, equals(2));
      final currentEntries = await vaultService.getAllEntries();
      expect(currentEntries.length, equals(2));
      expect(currentEntries.any((e) => e.title == 'Work Email'), isTrue);
      expect(currentEntries.any((e) => e.title == 'Safe Note'), isTrue);
    });

    test('rejects restore with wrong password', () async {
      await vaultService.createEntry(
        title: 'Bank',
        username: 'alice',
        password: 'BankPassword123',
      );

      final backupJson = await backupService.exportEncryptedBackup(
        vaultService: vaultService,
        backupPassword: testBackupPassword,
        kdfParams: fastParams,
      );

      expect(
        () => backupService.restoreBackup(
          backupJson: backupJson,
          backupPassword: 'WrongPassword999!',
          vaultService: vaultService,
        ),
        throwsA(isA<AuthenticationException>()),
      );
    });

    test('throws VaultLockedException when exporting locked vault', () async {
      vaultService.lockVault();

      expect(
        () => backupService.exportEncryptedBackup(
          vaultService: vaultService,
          backupPassword: testBackupPassword,
        ),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('restores backup to brand new vault on fresh device', () async {
      await vaultService.createEntry(
        title: 'Personal Cloud',
        username: 'alice',
        password: 'CloudPassword1!',
      );

      final backupJson = await backupService.exportEncryptedBackup(
        vaultService: vaultService,
        backupPassword: testBackupPassword,
        kdfParams: fastParams,
      );

      // Simulate new fresh device storage
      final freshStorage = InMemoryVaultStorage();
      final freshVaultService = VaultService(storage: freshStorage);

      final restored = await backupService.restoreToNewVault(
        backupJson: backupJson,
        backupPassword: testBackupPassword,
        newMasterPassword: 'BrandNewMasterPassword789!',
        vaultService: freshVaultService,
      );

      expect(restored.length, equals(1));
      expect(freshVaultService.isUnlocked, isTrue);

      final entries = await freshVaultService.getAllEntries();
      expect(entries.length, equals(1));
      expect(entries.first.title, equals('Personal Cloud'));
    });

    test('rejects tampered .llbak ciphertext before modifying vault', () async {
      await vaultService.createEntry(
        title: 'Untouched Entry',
        username: 'alice',
        password: 'InitialPassword!1',
      );

      final backupJson = await backupService.exportEncryptedBackup(
        vaultService: vaultService,
        backupPassword: testBackupPassword,
        kdfParams: fastParams,
      );

      final decoded = jsonDecode(backupJson) as Map<String, dynamic>;
      final rawPayload = base64Url.decode(decoded['payload'] as String);
      rawPayload[rawPayload.length - 1] ^= 0x01;
      decoded['payload'] = base64Url.encode(rawPayload);
      final tamperedJson = jsonEncode(decoded);

      await expectLater(
        backupService.restoreBackup(
          backupJson: tamperedJson,
          backupPassword: testBackupPassword,
          vaultService: vaultService,
        ),
        throwsA(isA<AuthenticationException>()),
      );

      final remaining = await vaultService.getAllEntries();
      expect(remaining, hasLength(1));
      expect(remaining.first.title, equals('Untouched Entry'));
    });

    test(
      'preserves totpSecret, category, favorite, timestamps, and TOTP code '
      'in restoreBackup and restoreToNewVault',
      () async {
        const totpSecret = 'JBSWY3DPEHPK3PXP';
        const fixedEpoch = 1700000010;
        final created = await vaultService.createEntry(
          title: '2FA Bank',
          username: 'alice@example.com',
          password: 'BankPassword!99',
          url: 'https://bank.example.com',
          notes: 'Primary 2FA entry',
          totpSecret: totpSecret,
          category: VaultEntryCategory.card,
          isFavorite: true,
        );
        final expectedCode = await TotpGenerator.generateCode(
          secret: totpSecret,
          timestampSeconds: fixedEpoch,
        );

        final backupJson = await backupService.exportEncryptedBackup(
          vaultService: vaultService,
          backupPassword: testBackupPassword,
          kdfParams: fastParams,
        );

        // 1. restoreBackup with overwriteExisting: true
        await backupService.restoreBackup(
          backupJson: backupJson,
          backupPassword: testBackupPassword,
          vaultService: vaultService,
          overwriteExisting: true,
        );
        final afterOverwrite = (await vaultService.getAllEntries()).single;
        expect(afterOverwrite, equals(created));
        expect(afterOverwrite.totpSecret, equals(totpSecret));
        expect(
          await TotpGenerator.generateCode(
            secret: afterOverwrite.totpSecret!,
            timestampSeconds: fixedEpoch,
          ),
          equals(expectedCode),
        );

        // 2. restoreBackup merging into empty vault (overwriteExisting: false)
        await vaultService.deleteEntry(created.id);
        await backupService.restoreBackup(
          backupJson: backupJson,
          backupPassword: testBackupPassword,
          vaultService: vaultService,
          overwriteExisting: false,
        );
        final afterMerge = (await vaultService.getAllEntries()).single;
        expect(afterMerge, equals(created));
        expect(afterMerge.totpSecret, equals(totpSecret));

        // 3. restoreToNewVault on fresh device
        final freshVaultService = VaultService(storage: InMemoryVaultStorage());
        await backupService.restoreToNewVault(
          backupJson: backupJson,
          backupPassword: testBackupPassword,
          newMasterPassword: 'BrandNewMasterPassword789!',
          vaultService: freshVaultService,
        );
        final afterNewVault = (await freshVaultService.getAllEntries()).single;
        expect(afterNewVault, equals(created));
        expect(afterNewVault.totpSecret, equals(totpSecret));
        expect(
          await TotpGenerator.generateCode(
            secret: afterNewVault.totpSecret!,
            timestampSeconds: fixedEpoch,
          ),
          equals(expectedCode),
        );
      },
    );
  });
}
