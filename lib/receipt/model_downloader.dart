import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Downloads the GGUF model on demand. It is never bundled in the installer.
///
/// Downloads go to a `.part` file and resume with an HTTP Range request if
/// interrupted. The file is only renamed into place once its size matches.
class ModelDownloader {
  static const fileName = 'Qwen2.5-1.5B-Instruct-Q4_K_M.gguf';
  static const url = 'https://huggingface.co/bartowski/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/$fileName';
  static const expectedBytes = 986048768; // ~940 MB

  static Future<File> modelFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}${Platform.pathSeparator}models${Platform.pathSeparator}$fileName');
  }

  static Future<bool> isDownloaded() async {
    final f = await modelFile();
    return f.existsSync() && f.lengthSync() == expectedBytes;
  }

  static Future<void> delete() async {
    final f = await modelFile();
    if (f.existsSync()) f.deleteSync();
    final part = File('${f.path}.part');
    if (part.existsSync()) part.deleteSync();
  }

  /// Streams progress from 0.0 to 1.0. Cancel the subscription to pause;
  /// calling again resumes from where it stopped.
  static Stream<double> download() async* {
    final target = await modelFile();
    if (await isDownloaded()) {
      yield 1.0;
      return;
    }
    target.parent.createSync(recursive: true);
    final part = File('${target.path}.part');
    var have = part.existsSync() ? part.lengthSync() : 0;

    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      if (have > 0) req.headers['Range'] = 'bytes=$have-';
      final res = await client.send(req);
      if (res.statusCode == 200) {
        have = 0; // server ignored Range, start over
      } else if (res.statusCode != 206) {
        throw HttpException('Model download failed (${res.statusCode})');
      }

      final sink = part.openWrite(mode: have > 0 ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in res.stream) {
          sink.add(chunk);
          have += chunk.length;
          yield have / expectedBytes;
        }
      } finally {
        await sink.flush();
        await sink.close();
      }
    } finally {
      client.close();
    }

    if (part.lengthSync() != expectedBytes) {
      throw const HttpException('Model download was incomplete. Try again.');
    }
    part.renameSync(target.path);
    yield 1.0;
  }
}
