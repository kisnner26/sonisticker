import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'myinstants.dart';

class Maker {
  static Future<File> fetchAudio(String url) async {
    if (url.startsWith('/')) return File(url); // audio importado por el usuario
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/src_${url.hashCode}.mp3');
    if (!f.existsSync()) await f.writeAsBytes(await Myinstants.download(url));
    return f;
  }

  /// Genera un mp4 512x512 de [seconds] s con la imagen y el tramo de audio.
  static Future<File> make({
    required String audioUrl,
    required String imagePath,
    required double start,
    required double seconds,
    required String name,
  }) async {
    final dir = await getTemporaryDirectory();
    final audio = await fetchAudio(audioUrl);
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final out = File('${dir.path}/$safe.mp4');
    if (out.existsSync()) out.deleteSync();
    final cmd = '-y -loop 1 -framerate 15 -i "$imagePath" '
        '-ss ${start.toStringAsFixed(2)} -t ${seconds.toStringAsFixed(2)} -i "${audio.path}" '
        '-vf "scale=512:512:force_original_aspect_ratio=increase,crop=512:512,format=yuv420p" '
        '-c:v libx264 -preset veryfast -tune stillimage -crf 28 '
        '-c:a aac -b:a 96k -ar 44100 -ac 2 -t ${seconds.toStringAsFixed(2)} '
        '-movflags +faststart "${out.path}"';
    final s = await FFmpegKit.execute(cmd);
    if (!ReturnCode.isSuccess(await s.getReturnCode())) {
      throw Exception('ffmpeg: ${(await s.getOutput() ?? '').split('\n').reversed.take(3).join(' ')}');
    }
    return out;
  }
}
