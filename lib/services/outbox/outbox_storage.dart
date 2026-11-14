import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'outbox_item.dart';

abstract class OutboxStorage {
  Future<List<OutboxItem>> load();
  Future<void> save(List<OutboxItem> items);

  /// Menyalin foto ke penyimpanan permanen aplikasi. Mengembalikan path baru.
  Future<String> keepPhoto(String sourcePath, String id);
  Future<void> deletePhoto(String? path);
}

/// Untuk pengujian dan web (tidak bertahan saat aplikasi ditutup).
class MemoryOutboxStorage implements OutboxStorage {
  List<OutboxItem> _items = [];

  @override
  Future<List<OutboxItem>> load() async => List.of(_items);

  @override
  Future<void> save(List<OutboxItem> items) async => _items = List.of(items);

  @override
  Future<String> keepPhoto(String sourcePath, String id) async => sourcePath;

  @override
  Future<void> deletePhoto(String? path) async {}
}

/// Antrean disimpan di folder dokumen aplikasi (privat, bertahan walau aplikasi ditutup).
class FileOutboxStorage implements OutboxStorage {
  Future<Directory> _dir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/outbox');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _queueFile() async => File('${(await _dir()).path}/queue.json');

  @override
  Future<List<OutboxItem>> load() async {
    try {
      final file = await _queueFile();
      if (!await file.exists()) return [];

      final raw = jsonDecode(await file.readAsString());
      if (raw is! List) return [];

      return raw
          .whereType<Map>()
          .map((e) => OutboxItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return []; // berkas rusak: mulai dari kosong
    }
  }

  @override
  Future<void> save(List<OutboxItem> items) async {
    final file = await _queueFile();
    final tmp = File('${file.path}.tmp');

    // Tulis ke berkas sementara lalu ganti, supaya tidak rusak bila terputus di tengah.
    await tmp.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
    await tmp.rename(file.path);
  }

  @override
  Future<String> keepPhoto(String sourcePath, String id) async {
    final target = '${(await _dir()).path}/$id.jpg';
    await File(sourcePath).copy(target);
    return target;
  }

  @override
  Future<void> deletePhoto(String? path) async {
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // sisa berkas tidak berbahaya
    }
  }
}
