import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('DecompressionStream')
extension type _DecompressionStream._(JSObject _) implements JSObject {
  external factory _DecompressionStream(String format);
}

@JS('Blob')
extension type _Blob._(JSObject _) implements JSObject {
  external factory _Blob(JSArray<JSAny> parts);
  external JSObject stream();
}

extension type _ReadableStream._(JSObject _) implements JSObject {
  external _ReadableStream pipeThrough(JSObject transform);
}

@JS('Response')
extension type _Response._(JSObject _) implements JSObject {
  external factory _Response(JSObject body);
  external JSPromise<JSString> text();
}

Future<Map<String, dynamic>> decodeOfflineDatasetBytes(Uint8List bytes) async {
  final blob = _Blob(<JSAny>[bytes.toJS].toJS);
  final decompressedStream = (blob.stream() as _ReadableStream).pipeThrough(
    _DecompressionStream('gzip'),
  );
  final jsonString = (await _Response(decompressedStream).text().toDart).toDart;
  return jsonDecode(jsonString) as Map<String, dynamic>;
}
