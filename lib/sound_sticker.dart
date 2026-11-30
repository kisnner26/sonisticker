import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'maker.dart';
import 'webp_exif.dart';

/// Las dos piezas de un sticker con sonido: WebP con EXIF de WhatsApp + audio Ogg/Opus mono 48 kHz.
class SoundSticker {
  final Uint8List webp, ogg;
  final double seconds;
  const SoundSticker(this.webp, this.ogg, this.seconds);

  static const maxBytes = 1000000;

  static Future<void> _run(String cmd, String fail) async {
    final s = await FFmpegKit.execute(cmd);
    if (!ReturnCode.isSuccess(await s.getReturnCode())) {
      throw Exception('$fail: ${(await s.getOutput() ?? '').split('\n').reversed.where((l) => l.trim().isNotEmpty).take(2).join(' ')}');
    }
  }

  static Future<SoundSticker> build({
    required String audioUrl,
    required String imagePath,
    required double start,
    required double seconds,
  }) async {
    final dir = await getTemporaryDirectory();
    final audio = await Maker.fetchAudio(audioUrl);
    final ogg = File('${dir.path}/ss.ogg');
    final raw = File('${dir.path}/ss_raw.webp');
    for (final f in [ogg, raw]) {
      if (f.existsSync()) f.deleteSync();
    }

    await _run(
        '-y -ss ${start.toStringAsFixed(2)} -t ${seconds.toStringAsFixed(2)} -i "${audio.path}" '
        '-vn -ac 1 -ar 48000 -c:a libopus -b:a 32k -f ogg "${ogg.path}"',
        'no se pudo codificar el audio');
    final oggBytes = await ogg.readAsBytes();
    if (oggBytes.isEmpty || oggBytes.length > maxBytes) throw Exception('el audio no cabe en 1 MB');

    Uint8List? webp;
    for (final q in [85, 70, 55, 40]) {
      if (raw.existsSync()) raw.deleteSync();
      await _run(
          '-y -i "$imagePath" '
          '-vf "scale=512:512:force_original_aspect_ratio=decrease,pad=512:512:(ow-iw)/2:(oh-ih)/2:color=0x00000000,format=rgba" '
          '-frames:v 1 -c:v libwebp -quality $q "${raw.path}"',
          'no se pudo convertir la imagen');
      final b = await raw.readAsBytes();
      final withMeta = injectWhatsappExif(b, {
        'sticker-pack-id': 'sonisticker',
        'sticker-pack-name': 'Sonisticker',
        'sticker-pack-publisher': 'Sonisticker',
        'emojis': ['\u{1F50A}'],
        'sound-sha256': base64Encode(sha256.convert(oggBytes).bytes),
      });
      if (withMeta.length <= maxBytes) {
        webp = withMeta;
        break;
      }
    }
    if (webp == null) throw Exception('la imagen no cabe en 1 MB como sticker');
    return SoundSticker(webp, oggBytes, seconds);
  }
}
