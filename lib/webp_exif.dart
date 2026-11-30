import 'dart:convert';
import 'dart:typed_data';

/// Metadatos de sticker de WhatsApp: bloque EXIF (TIFF big-endian) con la etiqueta 0x5741 ("WA")
/// que contiene un JSON UTF-8, dentro de un WebP extendido (VP8X + ... + EXIF).
Uint8List injectWhatsappExif(Uint8List webp, Map<String, Object?> meta, {int canvas = 512}) {
  final bd = ByteData.sublistView(webp);
  String tag(int o) => String.fromCharCodes(webp.sublist(o, o + 4));
  if (webp.length < 20 || tag(0) != 'RIFF' || tag(8) != 'WEBP') {
    throw const FormatException('no es un WebP');
  }

  final json = utf8.encode(jsonEncode(meta));
  // TIFF: "MM\0*", offset IFD=8, 1 entrada, etiqueta 0x5741, tipo 7 (undefined), cuenta, offset 22, sin IFD siguiente.
  final tiff = BytesBuilder()
    ..add([0x4D, 0x4D, 0x00, 0x2A, 0, 0, 0, 8])
    ..add([0, 1])
    ..add([0x57, 0x41])
    ..add([0, 7])
    ..add(_be32(json.length))
    ..add(_be32(22))
    ..add(json);
  final exif = tiff.toBytes();

  final body = BytesBuilder(); // todo lo que va tras 'WEBP'
  var o = 12;
  if (tag(12) == 'VP8X') {
    final vp8x = Uint8List.fromList(webp.sublist(12, 12 + 18));
    vp8x[8] |= 0x08; // bandera EXIF
    body.add(vp8x);
    o = 12 + 18;
  } else {
    final v = Uint8List(18);
    v.setRange(0, 4, 'VP8X'.codeUnits);
    ByteData.sublistView(v).setUint32(4, 10, Endian.little);
    v[8] = 0x08;
    final w = canvas - 1, h = canvas - 1;
    v[12] = w & 255;
    v[13] = (w >> 8) & 255;
    v[14] = (w >> 16) & 255;
    v[15] = h & 255;
    v[16] = (h >> 8) & 255;
    v[17] = (h >> 16) & 255;
    body.add(v);
  }
  // Conservar el resto de chunks salvo un EXIF previo.
  while (o + 8 <= webp.length) {
    final size = bd.getUint32(o + 4, Endian.little);
    final end = o + 8 + size + (size & 1);
    if (tag(o) != 'EXIF') body.add(webp.sublist(o, end > webp.length ? webp.length : end));
    o = end;
  }
  final ch = Uint8List(8);
  ch.setRange(0, 4, 'EXIF'.codeUnits);
  ByteData.sublistView(ch).setUint32(4, exif.length, Endian.little);
  body.add(ch);
  body.add(exif);
  if (exif.length.isOdd) body.addByte(0);

  final inner = body.toBytes();
  final out = Uint8List(12 + inner.length);
  out.setRange(0, 4, 'RIFF'.codeUnits);
  ByteData.sublistView(out).setUint32(4, 4 + inner.length, Endian.little);
  out.setRange(8, 12, 'WEBP'.codeUnits);
  out.setRange(12, out.length, inner);
  return out;
}

List<int> _be32(int v) => [(v >> 24) & 255, (v >> 16) & 255, (v >> 8) & 255, v & 255];
