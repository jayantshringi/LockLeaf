import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lockleaf/core/constants/security_constants.dart';
import 'package:lockleaf/core/crypto/argon2id_kdf_service.dart';
import 'package:lockleaf/core/crypto/cipher_algorithm.dart';
import 'package:lockleaf/core/crypto/cipher_service.dart';
import 'package:lockleaf/core/crypto/kdf_params.dart';
import 'package:lockleaf/core/crypto/managed_secret_key.dart';
import 'package:lockleaf/core/crypto/secure_random_service.dart';
import 'package:lockleaf/features/vault/data/sqlite_vault_storage.dart';
import 'package:lockleaf/features/vault/data/vault_database_opener.dart';
import 'package:lockleaf/features/vault/data/vault_database_schema.dart';
import 'package:lockleaf/features/vault/domain/vault_entry.dart';
import 'package:lockleaf/features/vault/domain/vault_entry_category.dart';
import 'package:lockleaf/features/vault/domain/vault_service.dart';
import 'package:lockleaf/features/vault/domain/vault_session.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Vault v1 to v2 SQLite onUpgrade migration', () {
    test(
      'seeds a real v1 SQLite DB, runs onUpgrade to v2, and decrypts entries',
      () async {
        final tempDir = Directory.systemTemp.createTempSync(
          'lockleaf_migration_test_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final dbPath = p.join(tempDir.path, 'v1_vault.db');
        final random = SecureRandomService();
        final kdf = Argon2idKdfService();
        final cipher = CipherService(randomService: random);

        const masterPassword = 'V1MigrationPassword!2026';
        const fastParams = KdfParams.testFast();
        const vaultId = 'vault-v1-migration-001';
        final now = DateTime.now().toUtc();
        final nowMillis = now.millisecondsSinceEpoch;

        final salt = random.generateSalt();
        final dekBytes = random.generateBytes(
          SecurityConstants.derivedKeyLengthBytes,
        );
        final dekKey = ManagedSecretKey.fromBytes(dekBytes);

        final masterKey = await kdf.deriveMasterKey(
          masterPassword: masterPassword,
          salt: salt,
          params: fastParams,
        );
        final wrappingKey = await kdf.deriveSubkey(
          masterKey: masterKey,
          context: 'lockleaf-dek-wrap-v1',
        );
        final wrappedDek = await cipher.encryptBytes(
          plaintext: dekBytes,
          key: wrappingKey,
          algorithm: VaultCipherAlgorithm.xchacha20Poly1305,
          associatedData: utf8.encode(VaultSession.dekWrapAad(vaultId)),
        );

        final entry1 = VaultEntry(
          id: 'entry-login-1',
          title: 'GitHub',
          username: 'jayant@example.com',
          password: 'SuperSecretLoginPass#1',
          url: 'https://github.com/login',
          notes: 'Primary developer account',
          totpSecret: 'JBSWY3DPEHPK3PXP',
          category: VaultEntryCategory.login,
          isFavorite: true,
          createdAt: now,
          updatedAt: now,
        );
        final entry2 = VaultEntry(
          id: 'entry-note-2',
          title: 'SSH Recovery Note',
          username: 'root',
          password: 'NoteSecretValue!99',
          notes: 'Offline backup key fingerprint',
          category: VaultEntryCategory.secureNote,
          createdAt: now,
          updatedAt: now,
        );

        final session = VaultSession(
          vaultId: vaultId,
          dek: dekKey,
          cipherAlgorithm: VaultCipherAlgorithm.xchacha20Poly1305,
        );

        final enc1 = await cipher.encryptBytes(
          plaintext: utf8.encode(jsonEncode(entry1.toJson())),
          key: dekKey,
          algorithm: VaultCipherAlgorithm.xchacha20Poly1305,
          associatedData: utf8.encode(session.entryAad(entry1.id)),
        );
        final enc2 = await cipher.encryptBytes(
          plaintext: utf8.encode(jsonEncode(entry2.toJson())),
          key: dekKey,
          algorithm: VaultCipherAlgorithm.xchacha20Poly1305,
          associatedData: utf8.encode(session.entryAad(entry2.id)),
        );

        masterKey.destroy();
        wrappingKey.destroy();
        dekKey.destroy();

        // 1. Seed a real version-1 SQLite DB without v2 recovery columns.
        final v1Db = await openDatabase(
          dbPath,
          version: 1,
          onCreate: (Database db, int version) async {
            await db.execute('''
CREATE TABLE ${VaultDatabaseSchema.metadataTable} (
  vault_id TEXT PRIMARY KEY,
  schema_version INTEGER NOT NULL,
  salt BLOB NOT NULL,
  kdf_params_json TEXT NOT NULL,
  cipher_algorithm TEXT NOT NULL,
  wrapped_dek BLOB NOT NULL,
  created_at INTEGER NOT NULL,
  updated_at INTEGER NOT NULL
)
''');
            await db.execute(VaultDatabaseSchema.createEntriesTableSql);
            await db.execute(
              VaultDatabaseSchema.createEntriesUpdatedAtIndexSql,
            );
          },
        );

        await v1Db.insert(VaultDatabaseSchema.metadataTable, <String, Object?>{
          'vault_id': vaultId,
          'schema_version': 1,
          'salt': salt,
          'kdf_params_json': jsonEncode(fastParams.toJson()),
          'cipher_algorithm': VaultCipherAlgorithm.xchacha20Poly1305.id,
          'wrapped_dek': wrappedDek.toBytes(),
          'created_at': nowMillis,
          'updated_at': nowMillis,
        });

        await v1Db.insert(VaultDatabaseSchema.entriesTable, <String, Object?>{
          'id': entry1.id,
          'encrypted_blob': enc1.toBytes(),
          'created_at': nowMillis,
          'updated_at': nowMillis,
        });
        await v1Db.insert(VaultDatabaseSchema.entriesTable, <String, Object?>{
          'id': entry2.id,
          'encrypted_blob': enc2.toBytes(),
          'created_at': nowMillis,
          'updated_at': nowMillis,
        });
        await v1Db.close();

        // 2. Open with VaultDatabaseOpener (v2) to trigger real onUpgrade.
        final storage = SqliteVaultStorage(
          opener: VaultDatabaseOpener(databasePath: dbPath),
        );
        addTearDown(storage.close);
        final vaultService = VaultService(
          storage: storage,
          randomService: random,
        );

        await vaultService.unlockVault(masterPassword);
        final entries = await vaultService.getAllEntries();
        expect(entries, hasLength(2));
        expect(entries.firstWhere((e) => e.id == entry1.id), equals(entry1));
        expect(entries.firstWhere((e) => e.id == entry2.id), equals(entry2));

        // 3. Provision a recovery key to verify the new v2 columns work.
        final recoveryKey = await vaultService.rotateRecoveryKey();
        expect(recoveryKey.formatted, isNotEmpty);

        final migratedMeta = await storage.getMetadata();
        expect(migratedMeta, isNotNull);
        expect(migratedMeta!.recoverySalt, isNotNull);
        expect(migratedMeta.recoveryWrappedDek, isNotNull);

        vaultService.lockVault();
        await vaultService.unlockVault(masterPassword);
        final entriesAfter = await vaultService.getAllEntries();
        expect(entriesAfter, hasLength(2));
        expect(
          entriesAfter.firstWhere((e) => e.id == entry1.id),
          equals(entry1),
        );
        expect(
          entriesAfter.firstWhere((e) => e.id == entry2.id),
          equals(entry2),
        );
      },
    );
  });
}
