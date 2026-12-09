import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gcmrlogistic/features/auth/login_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final file = File(LoginScreen.logoAsset);

  test('berkas logo ada di assets/images', () {
    expect(
      file.existsSync(),
      isTrue,
      reason:
          'Simpan logo di ${LoginScreen.logoAsset} (sejajar dengan folder lib).',
    );
  });

  test('nama berkas di disk persis sama (huruf besar/kecil) dengan yang dipakai kode', () {
    final wanted = LoginScreen.logoAsset.split('/').last;
    final onDisk = Directory('assets/images')
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .toList();

    expect(
      onDisk,
      contains(wanted),
      reason:
          'Di disk ada: $onDisk. Samakan LoginScreen.logoAsset, pubspec.yaml, dan nama berkas '
          '(Windows tidak membedakan huruf besar/kecil, tetapi Android, Linux, dan CI membedakan).',
    );
  });

  test('logo terdaftar di pubspec.yaml dengan nama yang sama persis', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    expect(pubspec, contains(LoginScreen.logoAsset));
  });

  test('aset terdaftar di manifest aplikasi dengan huruf yang sama persis', () async {
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);

    expect(
      manifest.listAssets(),
      contains(LoginScreen.logoAsset),
      reason:
          'Aplikasi mencari "${LoginScreen.logoAsset}", tetapi yang terdaftar: '
          '${manifest.listAssets().where((a) => a.startsWith('assets/')).toList()}. '
          'Bila logo tidak tampil di aplikasi, inilah penyebabnya.',
    );
  });

  test('logo adalah PNG sungguhan dengan ukuran wajar', () {
    final bytes = file.readAsBytesSync();

    expect(bytes.length, greaterThan(24));
    expect(bytes.sublist(0, 8), [
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
    ], reason: 'Bukan PNG (mungkin ekstensi diganti manual dari format lain).');

    final header = ByteData.sublistView(Uint8List.fromList(bytes), 16, 24);
    final width = header.getUint32(0);
    final height = header.getUint32(4);

    expect(
      width,
      inInclusiveRange(400, 3000),
      reason: 'Lebar $width px; saran 720 sampai 1200 px.',
    );
    expect(height, greaterThan(0));
    expect(
      bytes.length,
      lessThan(600 * 1024),
      reason: 'Berkas ${bytes.length ~/ 1024} KB; perkecil di bawah 600 KB.',
    );
  });
}
