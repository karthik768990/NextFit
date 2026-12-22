/// What the core needs from the outside world. Tests use simple stand-ins.
library;

import 'dart:io';
import 'dart:typed_data';

import '../engine/rules.dart';

/// One message on the phone, now or later. [ironing] adds the Done and Remind later buttons.
class Message {
  const Message(this.id, this.at, this.title, this.body, {this.ironing, this.gone, this.logo = BrandVariant.classic});
  final int id;
  final DateTime at;
  final String title, body;

  /// The outfit day an ironing reminder belongs to.
  final String? ironing;

  /// When it disappears by itself, so that hourly reminders never pile up.
  final Duration? gone;

  /// The logo of the day on which it is shown.
  final BrandVariant logo;
  Message withLogo(BrandVariant v) => Message(id, at, title, body, ironing: ironing, gone: gone, logo: v);
}

/// What the widget says until 7 PM, and after that.
class DayText {
  const DayText(this.logo, this.day, this.evening);
  final BrandVariant logo;
  final String day, evening;
}

abstract class Phone {
  /// Replaces everything that was scheduled before.
  Future<void> schedule(List<Message> messages);

  /// Wakes the app at this time, even when the phone sleeps.
  Future<void> wakeAt(DateTime time);

  /// Runs a sync as soon as there is a connection, and again until it is finished.
  Future<void> syncSoon();

  /// Hands over the coming days. Android changes the widget and, with [icon], the launcher icon by itself from then on.
  Future<void> showDays(Map<String, DayText> days, {required bool icon});
}

class ServerError implements Exception {
  ServerError(this.status, this.message, {this.missing = const []});
  final int status;
  final String message;
  final List<String> missing;
  @override
  String toString() => message;
}

/// The server cannot be reached. Everything on the phone goes on without it.
class Offline implements Exception {
  @override
  String toString() => 'The server cannot be reached.';
}

class RenderRequest {
  const RenderRequest(this.date, this.topId, this.bottomId, this.footwearId, this.layerId, this.replaces, {this.watchId});
  final String date, topId, bottomId, footwearId;
  final String? layerId, replaces, watchId;
  Map<String, dynamic> toJson() =>
      {'date': date, 'topId': topId, 'bottomId': bottomId, 'footwearId': footwearId, 'layerId': ?layerId, 'watchId': ?watchId, 'replaces': ?replaces};
}

class JobInfo {
  const JobInfo(this.id, this.status, this.note);
  final String id, status, note;
  factory JobInfo.fromJson(Map<String, dynamic> j) => JobInfo(j['jobId'], j['status'], j['note'] ?? '');
}

/// A NextFit version on the user's server, from server/deploy/publish_app.py.
class AppRelease {
  const AppRelease(this.version, this.build, this.sha256, this.size, this.notes);
  final String version, sha256, notes;
  final int build, size;
  factory AppRelease.fromJson(Map<String, dynamic> j) => AppRelease(j['version'], j['build'], j['sha256'], j['size'], j['notes'] ?? '');
  Map<String, dynamic> toJson() => {'version': version, 'build': build, 'sha256': sha256, 'size': size, 'notes': notes};
}

abstract class Server {
  /// null: nothing published yet.
  Future<AppRelease?> latestApp();

  /// Writes the published APK to [to], reporting the bytes received.
  Future<void> downloadApp(File to, void Function(int received) progress);

  Future<Map<String, dynamic>> health();
  Future<Map<String, dynamic>> ingest(String id, Uint8List photo, String fileName, String? slot);
  Future<void> saveItem(String id, Map<String, dynamic> body);
  Future<void> deleteItem(String id);
  Future<List<Map<String, dynamic>>> items();
  Future<Uint8List> itemImage(String id, String which);
  Future<void> uploadBody(Uint8List photo, String fileName);
  Future<List<JobInfo>> render(List<RenderRequest> outfits);
  Future<JobInfo> job(String id);
  Future<Uint8List> picture(String jobId, String size);
  Future<void> putBackup(Map<String, dynamic> body);
  Future<Map<String, dynamic>?> getBackup();
}
