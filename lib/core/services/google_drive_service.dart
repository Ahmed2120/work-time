import 'dart:io';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:work_time/data/repositories/database_handler.dart';

class CloudBackupMetadata {
  final DateTime modifiedTime;
  final int sizeBytes;

  CloudBackupMetadata({required this.modifiedTime, required this.sizeBytes});
}

class GoogleDriveService {
  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveAppdataScope],
  );

  GoogleSignInAccount? get currentUser => _googleSignIn.currentUser;

  Future<GoogleSignInAccount?> signIn() async {
    try {
      return await _googleSignIn.signIn();
    } catch (e) {
      debugPrint("Error signing in to Google: $e");
      rethrow;
    }
  }

  Future<GoogleSignInAccount?> signInSilently() async {
    try {
      return await _googleSignIn.signInSilently();
    } catch (e) {
      debugPrint("Error in Google silent sign-in: $e");
      return null;
    }
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
  }

  Future<drive.DriveApi?> _getDriveApi() async {
    final client = await _googleSignIn.authenticatedClient();
    if (client == null) return null;
    return drive.DriveApi(client);
  }

  /// Get backup file metadata stored in Google Drive appDataFolder
  Future<CloudBackupMetadata?> getCloudBackupInfo() async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) return null;

    final fileList = await driveApi.files.list(
      spaces: 'appDataFolder',
      q: "name = 'dgi.db' and trashed = false",
      $fields: 'files(id, name, modifiedTime, size)',
    );

    if (fileList.files == null || fileList.files!.isEmpty) {
      return null;
    }

    final file = fileList.files!.first;
    final modifiedTime = file.modifiedTime ?? DateTime.now();
    final size = int.tryParse(file.size ?? '0') ?? 0;

    return CloudBackupMetadata(modifiedTime: modifiedTime, sizeBytes: size);
  }

  /// Creates a consistent single-file SQLite snapshot before uploading.
  Future<File> _createSafeSnapshot() async {
    final dbDir = await getDatabasesPath();
    final dbPath = join(dbDir, 'dgi.db');
    final dbFile = File(dbPath);

    if (!await dbFile.exists()) {
      throw Exception('ملف قواعد البيانات المحلي غير موجود');
    }

    final snapshotPath = join(dbDir, 'dgi_backup_snapshot.db');
    final snapshotFile = File(snapshotPath);
    if (await snapshotFile.exists()) {
      await snapshotFile.delete();
    }

    try {
      final db = await DatabaseHandler().initializeDB();
      final escapedPath = snapshotPath.replaceAll("'", "''");
      await db.execute("VACUUM INTO '$escapedPath'");
      if (await snapshotFile.exists() && await snapshotFile.length() > 0) {
        return snapshotFile;
      }
    } catch (e) {
      debugPrint('VACUUM INTO fallback to file copy: $e');
    }

    return dbFile.copy(snapshotPath);
  }

  /// Upload local SQLite dgi.db snapshot to Google Drive appDataFolder with progress callback.
  Future<int> uploadDatabase({
    void Function(int sentBytes, int totalBytes)? onProgress,
  }) async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('لم يتم تسجيل الدخول في حساب Google');
    }

    final snapshotFile = await _createSafeSnapshot();
    try {
      final fileSize = await snapshotFile.length();
      int sentBytes = 0;

      final progressStream = snapshotFile.openRead().map((chunk) {
        sentBytes += chunk.length;
        onProgress?.call(sentBytes, fileSize);
        return chunk;
      });

      final media = drive.Media(progressStream, fileSize);

      // Search if file already exists in appDataFolder
      final fileList = await driveApi.files.list(
        spaces: 'appDataFolder',
        q: "name = 'dgi.db' and trashed = false",
        $fields: 'files(id)',
      );

      if (fileList.files != null && fileList.files!.isNotEmpty) {
        final existingFileId = fileList.files!.first.id!;
        final updatedFile = drive.File()..modifiedTime = DateTime.now().toUtc();
        await driveApi.files.update(
          updatedFile,
          existingFileId,
          uploadMedia: media,
        );
      } else {
        final fileMetadata = drive.File()
          ..name = 'dgi.db'
          ..parents = ['appDataFolder'];
        await driveApi.files.create(fileMetadata, uploadMedia: media);
      }

      onProgress?.call(fileSize, fileSize);
      return fileSize;
    } finally {
      try {
        if (await snapshotFile.exists()) {
          await snapshotFile.delete();
        }
      } catch (_) {}
    }
  }

  /// Download dgi.db from Google Drive appDataFolder and replace local database
  Future<bool> restoreDatabase() async {
    final driveApi = await _getDriveApi();
    if (driveApi == null) {
      throw Exception('لم يتم تسجيل الدخول في حساب Google');
    }

    final fileList = await driveApi.files.list(
      spaces: 'appDataFolder',
      q: "name = 'dgi.db' and trashed = false",
      $fields: 'files(id, size)',
    );

    if (fileList.files == null || fileList.files!.isEmpty) {
      throw Exception('لا توجد نسخة احتياطية على Google Drive لـ هذا الحساب');
    }

    final fileId = fileList.files!.first.id!;
    final drive.Media downloadedMedia =
        await driveApi.files.get(
              fileId,
              downloadOptions: drive.DownloadOptions.fullMedia,
            )
            as drive.Media;

    // Close active SQLite DB connection to allow file overwrite
    await DatabaseHandler().closeDatabase();

    final dbPath = join(await getDatabasesPath(), 'dgi.db');
    final dbFile = File(dbPath);

    // Write downloaded stream to a temp file first, then overwrite
    final tempPath = '$dbPath.tmp';
    final tempFile = File(tempPath);
    if (await tempFile.exists()) {
      await tempFile.delete();
    }

    final sink = tempFile.openWrite();
    await downloadedMedia.stream.pipe(sink);

    // Overwrite actual DB file
    if (await dbFile.exists()) {
      await dbFile.delete();
    }
    await tempFile.copy(dbPath);
    await tempFile.delete();

    // Re-initialize DatabaseHandler
    await DatabaseHandler().initializeDB();

    return true;
  }
}
