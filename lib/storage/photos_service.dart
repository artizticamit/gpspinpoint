import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PhotosService {
  final Future<Directory> Function()? _directoryProvider;

  PhotosService({Future<Directory> Function()? directoryProvider})
      : _directoryProvider = directoryProvider;

  Future<Directory> getPhotosDir() async {
    final dirProvider = _directoryProvider;
    final doc = dirProvider != null
        ? await dirProvider()
        : await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(doc.path, 'photos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<String> savePhoto(File file, String filename) async {
    final dir = await getPhotosDir();
    final safeName = p.basename(filename);
    final dest = File(p.join(dir.path, safeName));
    await file.copy(dest.path);
    return dest.path;
  }

  Future<bool> deletePhotoFile(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> photoExists(String path) async {
    try {
      return await File(path).exists();
    } catch (_) {
      return false;
    }
  }
}
