import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:native_messaging_host/native_messaging_host.dart';
import 'package:test/test.dart';

void main() {
  group('native messaging frames', () {
    test('encodes and decodes a JSON object', () {
      final Uint8List encoded = encodeMessage({'text': 'Hello', 'count': 3});

      expect(encoded.length, greaterThan(4));
      expect(decodeMessage(encoded), {'text': 'Hello', 'count': 3});
    });

    test('rejects an incomplete payload', () {
      final Uint8List buffer = Uint8List.fromList(<int>[5, 0, 0, 0, 123]);

      expect(() => decodeMessage(buffer), throwsArgumentError);
    });

    test('rejects a non-object JSON payload', () {
      final Uint8List encoded = Uint8List.fromList(<int>[2, 0, 0, 0, 91, 93]);

      expect(() => decodeMessage(encoded), throwsFormatException);
    });

    test('buffers split and consecutive frames', () {
      final NativeMessageBuffer buffer = NativeMessageBuffer();
      final Uint8List first = encodeMessage({'text': 'first'});
      final Uint8List second = encodeMessage({'text': 'second'});
      final Uint8List combined = Uint8List.fromList(<int>[...first, ...second]);

      buffer.add(combined.sublist(0, 2));
      expect(buffer.takeFrames(), isEmpty);

      buffer.add(combined.sublist(2));
      final List<Uint8List> frames = buffer.takeFrames();
      expect(frames, hasLength(2));
      expect(decodeMessage(frames[0]), {'text': 'first'});
      expect(decodeMessage(frames[1]), {'text': 'second'});
    });

    test('reads an offset-aware framed buffer', () {
      final Uint8List frame = encodeMessage({'text': 'offset'});
      final Uint8List container = Uint8List.fromList(<int>[255, ...frame]);

      expect(decodeMessage(container.sublist(1)), {'text': 'offset'});
    });
  });

  test('captureStdin closes and writes a framed JSON line', () async {
    final Directory tempDirectory = await Directory.systemTemp.createTemp(
      'native_messaging_host_test',
    );
    final String logPath =
        '${tempDirectory.path}${Platform.pathSeparator}log.jsonl';
    final Uint8List frame = encodeMessage({'text': 'logged'});

    final IOSink logSink = captureStdin(frame, outdir: logPath, framed: true);
    await logSink.flush();
    await logSink.close();

    final String log = await File(logPath).readAsString();
    expect(jsonDecode(log.trim()), {'text': 'logged'});
    await tempDirectory.delete(recursive: true);
  });
}
