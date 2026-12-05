import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pinpoint/storage/photos_service.dart';

void main() {
  test('PhotosService saves, checks, and deletes local photo files', () async {
    final tempDir = await Directory.systemTemp.createTemp('pinpoint_photos_');
    addTearDown(() => tempDir.delete(recursive: true));

    final sourceFile = File('${tempDir.path}/source.jpg');
    await sourceFile.writeAsBytes([1, 2, 3, 4]);

    final photosService = PhotosService(
      directoryProvider: () async => tempDir,
    );

    final savedPath = await photosService.savePhoto(sourceFile, 'pin_1.jpg');
    expect(await photosService.photoExists(savedPath), isTrue);

    final deleted = await photosService.deletePhotoFile(savedPath);
    expect(deleted, isTrue);
    expect(await photosService.photoExists(savedPath), isFalse);
  });
}
