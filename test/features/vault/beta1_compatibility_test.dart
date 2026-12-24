import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/errors/app_exception.dart';
import 'package:lockleaf/features/backup/domain/backup_service.dart';
import 'package:lockleaf/features/backup/domain/encrypted_backup_payload.dart';
import 'package:lockleaf/features/backup/domain/recovery_key.dart';
import 'package:lockleaf/features/tools/domain/totp_generator.dart';
import 'package:lockleaf/features/vault/data/sqlite_vault_storage.dart';
import 'package:lockleaf/features/vault/data/vault_database_opener.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('v0.1.0-beta.1 compatibility fixtures', () {
    late Map<String, dynamic> meta;
    late List<VaultEntry> expectedEntries;

    setUp(() {
      final metaFile =
          File(p.join('test', 'fixtures', 'beta1_fixture_meta.json'));
      meta = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;
      expectedEntries = (meta['entries'] as List<dynamic>)
          .map((e) => VaultEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    });

    test(
      'unlocks real beta.1 SQLite vault, decrypts entries, re-keys, and resets via recovery key',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'lockleaf_beta1_compat_',
        );
        final tempDbPath = p.join(tempDir.path, 'beta1_vault.db');
        File(p.join('test', 'fixtures', 'beta1_vault.db')).copySync(tempDbPath);

        final storage = SqliteVaultStorage(
          opener: VaultDatabaseOpener(databasePath: tempDbPath),
        );
        addTearDown(() async {
          await storage.close();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final vaultService = VaultService(storage: storage);
        final masterPassword = meta['masterPassword'] as String;
        final recoveryKeyStr = meta['recoveryKey'] as String;

        // 1. Reject wrong password on beta.1 vault.
        await expectLater(
          vaultService.unlockVault('WrongPassword!999'),
          throwsA(isA<AuthenticationException>()),
        );

        // 2. Unlock real beta.1 vault and verify all entries decrypt intact.
        await vaultService.unlockVault(masterPassword);
        final decrypted = await vaultService.getAllEntries();
        expect(decrypted, hasLength(expectedEntries.length));
        for (final expected in expectedEntries) {
          final actual = decrypted.firstWhere((e) => e.id == expected.id);
          expect(actual, equals(expected));
        }

        // 3. Re-key (change master password) and confirm old fails, new works.
        const newPassword = 'Beta2-Rekeyed-Pass!2026';
        await vaultService.changeMasterPassword(
          currentPassword: masterPassword,
          newPassword: newPassword,
        );
        vaultService.lockVault();

        await expectLater(
          vaultService.unlockVault(masterPassword),
          throwsA(isA<AuthenticationException>()),
        );

        await vaultService.unlockVault(newPassword);
        final afterRekey = await vaultService.getAllEntries();
        expect(afterRekey, hasLength(expectedEntries.length));
        for (final expected in expectedEntries) {
          final actual = afterRekey.firstWhere((e) => e.id == expected.id);
          expect(actual, equals(expected));
        }

        // 4. Reset via original beta.1 recovery key and verify entries persist.
        vaultService.lockVault();
        const resetPassword = 'Beta2-Recovered-Pass!2026';
        await vaultService.resetMasterPasswordWithRecoveryKey(
          recoveryKey: RecoveryKey.fromString(recoveryKeyStr),
          newPassword: resetPassword,
        );
        vaultService.lockVault();

        await vaultService.unlockVault(resetPassword);
        final afterRecovery = await vaultService.getAllEntries();
        expect(afterRecovery, hasLength(expectedEntries.length));
      },
    );

    test(
      'restores real beta.1 .llbak backup into a fresh beta.2 SQLite vault',
      () async {
        final backupJson = File(
          p.join('test', 'fixtures', 'beta1_backup.llbak'),
        ).readAsStringSync();
        final backupPassword = meta['backupPassword'] as String;

        final header = EncryptedBackupPayload.inspect(backupJson);
        expect(header.vaultId, equals(meta['vaultId']));
        expect(header.entryCount, equals(expectedEntries.length));

        final tempDir = Directory.systemTemp.createTempSync(
          'lockleaf_beta1_backup_',
        );
        final freshDbPath = p.join(tempDir.path, 'restored_beta2.db');
        final storage = SqliteVaultStorage(
          opener: VaultDatabaseOpener(databasePath: freshDbPath),
        );
        addTearDown(() async {
          await storage.close();
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final vaultService = VaultService(storage: storage);
        final backupService = BackupService();

        // Wrong backup password must fail.
        await expectLater(
          backupService.restoreToNewVault(
            backupJson: backupJson,
            backupPassword: 'WrongBackupPassword!',
            newMasterPassword: 'FreshMasterPassword!2026',
            vaultService: vaultService,
          ),
          throwsA(isA<AuthenticationException>()),
        );

        // Restore beta.1 backup into fresh beta.2 vault.
        await backupService.restoreToNewVault(
          backupJson: backupJson,
          backupPassword: backupPassword,
          newMasterPassword: 'FreshMasterPassword!2026',
          vaultService: vaultService,
        );

        final restoredEntries = await vaultService.getAllEntries();
        expect(restoredEntries, hasLength(expectedEntries.length));
        for (final expected in expectedEntries) {
          final match = restoredEntries.firstWhere(
            (e) => e.id == expected.id,
          );
          expect(match, equals(expected));
          expect(match.totpSecret, equals(expected.totpSecret));
        }

        // Verify the TOTP entry recovered from the real beta.1 .llbak
        // generates the exact same rolling 6-digit code.
        final totpExpected = expectedEntries.firstWhere((e) => e.hasTotp);
        final totpRestored = restoredEntries.firstWhere(
          (e) => e.id == totpExpected.id,
        );
        const sampleEpoch = 1700000010;
        expect(
          await TotpGenerator.generateCode(
            secret: totpRestored.totpSecret!,
            timestampSeconds: sampleEpoch,
          ),
          equals(
            await TotpGenerator.generateCode(
              secret: totpExpected.totpSecret!,
              timestampSeconds: sampleEpoch,
            ),
          ),
        );
      },
    );
  });
}
