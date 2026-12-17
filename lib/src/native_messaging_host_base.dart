import 'dart:convert' as dart_convert;
import 'dart:io' as dart_io;
import 'dart:typed_data' as typed_data;

/// Captures a readable JSON line to disk.
/// If [framed] is true, the first 4 bytes are treated as a 32-bit
/// little-endian length prefix and are excluded from the logged payload.
dart_io.IOSink captureStdin(
  List<int> bytes, {
  String outdir = 'log.jsonl',
  bool framed = false,
}) {
  final dart_io.IOSink sink = dart_io.File(
    outdir,
  ).openWrite(mode: dart_io.FileMode.append);

  try {
    List<int> payload = bytes;
    if (framed && bytes.length >= 4) {
      final typed_data.Uint8List data = typed_data.Uint8List.fromList(bytes);
      final int messageLength = data.buffer.asByteData().getUint32(
        0,
        typed_data.Endian.little,
      );
      if (bytes.length >= 4 + messageLength) {
        payload = bytes.sublist(4, 4 + messageLength);
      }
    }

    final String text = dart_convert.utf8.decode(payload);
    sink.writeln(text);
  } on FormatException {
    sink.writeln('<<binary ${bytes.length} bytes>>');
  }

  return sink;
}

/// Encodes a JSON object as a native-messaging frame.
typed_data.Uint8List encodeMessage(Map<String, dynamic> data) {
  final String jsonString = dart_convert.jsonEncode(data);
  final typed_data.Uint8List encodedJson = typed_data.Uint8List.fromList(
    dart_convert.utf8.encode(jsonString),
  );
  final int messageLength = encodedJson.length;

  if (messageLength > 0xffffffff) {
    throw ArgumentError.value(
      messageLength,
      'messageLength',
      'Native messaging payload exceeds the 32-bit length limit',
    );
  }

  const int offset = 4;
  final typed_data.Uint8List buffer = typed_data.Uint8List(
    offset + messageLength,
  );
  buffer.buffer.asByteData().setUint32(
    0,
    messageLength,
    typed_data.Endian.little,
  );
  buffer.setRange(offset, offset + messageLength, encodedJson);

  return buffer;
}

/// Decodes a complete framed native-messaging buffer.
Map<String, dynamic> decodeMessage(typed_data.Uint8List data) {
  if (data.length < 4) {
    throw ArgumentError('Data too short to contain a 4-byte length prefix');
  }

  final typed_data.ByteData byteData = data.buffer.asByteData(
    data.offsetInBytes,
    data.lengthInBytes,
  );
  final int messageLength = byteData.getUint32(0, typed_data.Endian.little);
  const int offset = 4;
  final int end = offset + messageLength;

  if (data.length < end) {
    throw ArgumentError(
      'Incomplete payload: expected $messageLength bytes, '
      'have ${data.length - offset}',
    );
  }

  final typed_data.Uint8List payload = data.sublist(offset, end);
  final String jsonText = dart_convert.utf8.decode(payload);
  final Object? decoded = dart_convert.jsonDecode(jsonText);
  if (decoded is! Map<String, dynamic>) {
    throw FormatException('Native messaging payload must be a JSON object');
  }

  return decoded;
}

/// Accumulates stdin chunks and returns complete native-messaging frames.
class NativeMessageBuffer {
  final List<int> _bytes = <int>[];

  void add(List<int> bytes) {
    _bytes.addAll(bytes);
  }

  List<typed_data.Uint8List> takeFrames() {
    final List<typed_data.Uint8List> frames = <typed_data.Uint8List>[];

    while (_bytes.length >= 4) {
      final typed_data.Uint8List prefix = typed_data.Uint8List.fromList(
        _bytes.sublist(0, 4),
      );
      final int messageLength = prefix.buffer.asByteData().getUint32(
        0,
        typed_data.Endian.little,
      );
      final int frameLength = 4 + messageLength;

      if (_bytes.length < frameLength) {
        break;
      }

      frames.add(typed_data.Uint8List.fromList(_bytes.sublist(0, frameLength)));
      _bytes.removeRange(0, frameLength);
    }

    return frames;
  }
}
