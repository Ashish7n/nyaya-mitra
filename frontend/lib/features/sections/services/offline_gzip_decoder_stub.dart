import 'dart:typed_data';

Future<Map<String, dynamic>> decodeOfflineDatasetBytes(Uint8List bytes) {
  throw UnsupportedError(
    'Offline gzip dataset decoding is not supported on this platform.',
  );
}
