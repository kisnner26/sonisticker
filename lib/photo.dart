import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pro_image_editor/pro_image_editor.dart';

/// Abre el editor de fotos (recortar, girar, filtros, ajustes, texto, dibujo, emojis) y devuelve la ruta
/// de la imagen editada, o null si se cancela.
Future<String?> editPhoto(BuildContext context, String path) async {
  String? result;
  await Navigator.push(
    context,
    MaterialPageRoute(
      builder: (c) => ProImageEditor.file(
        File(path),
        callbacks: ProImageEditorCallbacks(
          onImageEditingComplete: (Uint8List bytes) async {
            final dir = await getTemporaryDirectory();
            final f = File('${dir.path}/foto_${DateTime.now().millisecondsSinceEpoch}.jpg');
            await f.writeAsBytes(bytes);
            result = f.path;
            // El editor muestra un cuadro de carga mientras termina este callback y lo cierra el mismo.
            // Cerramos solo el editor, y solo cuando ya es la pantalla de arriba, para no cerrar de mas.
            _closeEditorRoute(c);
          },
          onCloseEditor: (_) {
            if (c.mounted) Navigator.pop(c);
          },
        ),
      ),
    ),
  );
  return result;
}

Future<void> _closeEditorRoute(BuildContext c) async {
  for (var i = 0; i < 12; i++) {
    await Future.delayed(const Duration(milliseconds: 100));
    if (!c.mounted) return; // el editor ya se cerro
    if (ModalRoute.of(c)?.isCurrent ?? false) {
      Navigator.pop(c);
      return;
    }
  }
  // Pasado un rato, algo (el cuadro de carga) sigue encima: cerrarlo y volver a comprobar.
  if (c.mounted) {
    Navigator.pop(c);
    await _closeEditorRoute(c);
  }
}
