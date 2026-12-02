import 'dart:io';

import 'package:sqflite/sqflite.dart' as sqflite;

import '../../data/repositories/sync_log_repository.dart';

/// Saves the phone's `sync_log` as CSV for the pandas scripts.
///
/// The file goes next to the database, inside the app's private folder, so
/// no storage permission or extra package is needed. A debug build lets
/// the Mac read it with `adb` (experiments/scripts/pull_phone_log.sh):
///   adb exec-out run-as lk.littlebloom.little_bloom cat databases/exports/sync_log.csv
class ResultsExport {
  ResultsExport(this.logs, {Future<String> Function()? folder}) : _folder = folder ?? sqflite.getDatabasesPath;

  final SyncLogRepository logs;
  final Future<String> Function() _folder;

  static const fileName = 'sync_log.csv';
  static const adbCommand =
      'adb exec-out run-as lk.littlebloom.little_bloom cat databases/exports/$fileName > experiments/data/phone_sync_log.csv';

  /// Writes every run, oldest first; returns the file.
  Future<File> save() async {
    final dir = Directory('${await _folder()}/exports');
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    return file.writeAsString(await logs.toCsv(), flush: true);
  }
}
