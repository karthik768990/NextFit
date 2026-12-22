import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' show sha256;
import 'package:path/path.dart' as p;

import '../data/db.dart';
import 'ports.dart';

/// What only Android can do.
abstract class Installer {
  /// The installed version name and build number.
  Future<(String, int)> version();

  /// Whether the user allowed NextFit to install apps ("Install unknown apps").
  Future<bool> allowed();
  Future<void> askToAllow();

  /// Hands the APK to Android's package installer, which asks the user to confirm.
  Future<void> install(String path);
}

/// The user still has to allow NextFit to install apps, once.
class NeedsPermission implements Exception {
  @override
  String toString() => 'Allow NextFit to install updates first.';
}

/// Finds, downloads and installs new versions from the user's own server.
class Updater {
  Updater(this.server, this.db, this.files, this.installer, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Server server;
  final AppDb db;
  final Directory files;
  final Installer installer;
  final DateTime Function() clock;

  static const checkEvery = Duration(hours: 6);

  /// The release waiting to be installed, as last seen. Cleared once it is installed.
  static AppRelease? ready(String? kv) => kv == null ? null : AppRelease.fromJson(jsonDecode(kv));

  Directory get _folder => Directory(p.join(files.path, 'update'));

  /// Asks the server. Returns the newer release, or null when the app is up to date.
  Future<AppRelease?> check() async {
    final r = await server.latestApp();
    final (_, mine) = await installer.version();
    await db.write('updateChecked', clock().toIso8601String());
    final newer = r != null && r.build > mine ? r : null;
    if (newer == null) {
      await _installed();
    } else {
      await db.write('updateReady', jsonEncode(newer.toJson()));
    }
    return newer;
  }

  /// Nothing waiting any more: the notice goes, and the downloaded file too.
  Future<void> _installed() async {
    await db.write('updateReady', null);
    if (_folder.existsSync()) await _folder.delete(recursive: true);
  }

  /// On opening the app: at most every few hours.
  Future<AppRelease?> checkIfDue() async {
    final waiting = ready(await db.read('updateReady'));
    final (_, mine) = await installer.version();
    if (waiting != null && waiting.build <= mine) await _installed(); // just updated: no need to ask the server
    final last = DateTime.tryParse(await db.read('updateChecked') ?? '');
    if (last != null && !clock().isBefore(last) && clock().difference(last) < checkEvery) return ready(await db.read('updateReady'));
    return check();
  }

  /// In the background: one notification per new version, not one every few hours.
  Future<void> notifyIfNew(Future<void> Function(AppRelease) notify) async {
    final r = await check();
    if (r == null || await db.read('updateNotified') == '${r.build}') return;
    await notify(r);
    await db.write('updateNotified', '${r.build}');
  }

  /// Downloads the APK once, and only keeps a file whose checksum matches what the server published.
  Future<File> download(AppRelease r, void Function(double share) progress) async {
    await _folder.create(recursive: true);
    final apk = File(p.join(_folder.path, 'nextfit-${r.build}.apk'));
    if (apk.existsSync() && await _matches(apk, r)) return apk;
    for (final old in _folder.listSync()) {
      old.deleteSync();
    }
    final part = File('${apk.path}.part');
    await server.downloadApp(part, (got) => progress(r.size == 0 ? 0 : (got / r.size).clamp(0, 1)));
    if (!await _matches(part, r)) {
      await part.delete();
      throw const FormatException('The download was damaged. Try again.');
    }
    return part.rename(apk.path);
  }

  Future<bool> _matches(File f, AppRelease r) async => await f.length() == r.size && (await sha256.bind(f.openRead()).first).toString() == r.sha256;

  /// Downloads and starts the installation. Android then shows its own confirmation.
  Future<void> install(AppRelease r, void Function(double share) progress) async {
    if (!await installer.allowed()) throw NeedsPermission();
    final apk = await download(r, progress);
    await installer.install(apk.path);
  }
}
