import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whatsapp_stickers_exporter/whatsapp_stickers_exporter.dart';

/// Paquete propio de la app: stickers WebP estaticos (sin sonido, limite de la API de WhatsApp).
class Pack {
  static const id = 'sonisticker_pack';
  static const minStickers = 3, maxStickers = 30;

  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/pack');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Future<List<File>> list() async {
    final files = (await _dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.webp')).toList();
    files.sort((a, b) => a.path.compareTo(b.path));
    return files;
  }

  static Future<File> add(String imagePath) async {
    if ((await list()).length >= maxStickers) throw Exception('el paquete ya tiene $maxStickers stickers');
    final out = File('${(await _dir()).path}/${DateTime.now().millisecondsSinceEpoch}.webp');
    // WhatsApp exige 512x512 y menos de 100 KB: bajamos la calidad hasta que quepa.
    for (final q in [85, 70, 55, 40, 25]) {
      if (out.existsSync()) out.deleteSync();
      final s = await FFmpegKit.execute('-y -i "$imagePath" '
          '-vf "scale=512:512:force_original_aspect_ratio=decrease,pad=512:512:(ow-iw)/2:(oh-ih)/2:color=0x00000000,format=rgba" '
          '-frames:v 1 -c:v libwebp -quality $q "${out.path}"');
      if (!ReturnCode.isSuccess(await s.getReturnCode())) throw Exception('no se pudo convertir la imagen');
      if (out.lengthSync() <= 100 * 1024) return out;
    }
    out.deleteSync();
    throw Exception('la imagen pesa demasiado como sticker');
  }

  static Future<void> remove(File f) async {
    if (f.existsSync()) f.deleteSync();
  }

  /// Crea el paquete dentro de WhatsApp (abre WhatsApp para confirmar).
  static Future<void> export() async {
    final files = await list();
    if (files.length < minStickers) throw Exception('hacen falta al menos $minStickers stickers');
    final dir = await _dir();
    final tray = File('${dir.path}/tray.png');
    if (tray.existsSync()) tray.deleteSync();
    final s = await FFmpegKit.execute('-y -i "${files.first.path}" -vf scale=96:96 -frames:v 1 "${tray.path}"');
    if (!ReturnCode.isSuccess(await s.getReturnCode())) throw Exception('no se pudo crear el icono del paquete');
    final stickers = [
      for (final f in files) [WhatsappStickerImage.fromFile(f.path).path, '\u{1F642}']
    ];
    await WhatsappStickersExporter().addStickerPack(
      id,
      'Sonisticker',
      'Sonisticker',
      WhatsappStickerImage.fromFile(tray.path).path,
      '',
      '',
      '',
      false,
      stickers,
    );
  }
}
