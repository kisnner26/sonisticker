import 'dart:io';
import 'dart:typed_data';
import 'package:sonisticker/webp_exif.dart';

void main() {
  final src = File(Platform.environment['IN']!).readAsBytesSync();
  final out = injectWhatsappExif(Uint8List.fromList(src), {
    'sticker-pack-id': 'x',
    'sticker-pack-name': 'Sonisticker',
    'emojis': ['x'],
    'sound-sha256': 'abc='
  });
  File(Platform.environment['OUT']!).writeAsBytesSync(out);
}
