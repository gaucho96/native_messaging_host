import 'dart:io' as io;
import 'dart:typed_data' as typed_data;
import 'package:native_messaging_host/native_messaging_host.dart';

void main(List<String> arguments) {
  final NativeMessageBuffer buffer = NativeMessageBuffer();
  Future<void> processing = Future<void>.value();
  io.ProcessSignal.sigint.watch().listen((signal) {
    io.exit(0);
  });
  io.stdin.listen(
    (data) {
      buffer.add(data);
      processing = processing
          .then((_) async {
            for (final typed_data.Uint8List frame in buffer.takeFrames()) {
              try {
                final io.IOSink logSink = captureStdin(frame, framed: true);
                await logSink.flush();
                await logSink.close();
              } catch (error) {
                io.stderr.writeln('Native messaging log rejected: $error');
              }

              try {
                final Map<String, dynamic> decodedMessage = decodeMessage(
                  frame,
                );
                decodedMessage['text'] = 'Hello from Dart';

                final typed_data.Uint8List encoded = encodeMessage(
                  decodedMessage,
                );
                io.stdout.add(encoded);
                await io.stdout.flush();
              } catch (error) {
                io.stderr.writeln('Native messaging frame rejected: $error');
              }
            }
          })
          .catchError((Object error) {
            io.stderr.writeln('Native messaging processing failed: $error');
          });
    },
    onDone: () async {
      await processing;
      io.exit(0);
    },
  );
}
