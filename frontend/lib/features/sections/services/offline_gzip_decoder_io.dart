import 'dart:convert';
import 'dart:io' show Platform, gzip;
import 'dart:isolate';
import 'dart:typed_data';

Future<Map<String, dynamic>> decodeOfflineDatasetBytes(Uint8List bytes) {
  Map<String, dynamic> decode() {
    final jsonStr = utf8.decode(gzip.decode(bytes));
    return jsonDecode(jsonStr) as Map<String, dynamic>;
  }

  if (Platform.environment.containsKey('FLUTTER_TEST')) {
    return Future<Map<String, dynamic>>.value(decode());
  }
  return Isolate.run(decode);
}
