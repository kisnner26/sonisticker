<p align="center"><img src="assets/icon.png" width="120" alt="Sonisticker"></p>

# Sonisticker

App de Flutter (iOS y Android) para hacer stickers de WhatsApp con sonido: eliges un audio, una imagen y el tramo, y la app genera el sticker.

## Qué hace

- Busca sonidos de memes en [myinstants](https://www.myinstants.com) o usa tus propios audios (archivo de audio o sonido de un video, convertido a mp3, con selección del tramo).
- Editor de fotos integrado: recortar, girar, filtros, ajustes, texto, dibujo.
- Tres formas de llevarlo a WhatsApp:
  1. **Galería:** guarda un video de 512x512 con el audio y lo conviertes con Crear dentro de WhatsApp. Es la vía oficial.
  2. **Paquete sin sonido:** agrega tus imágenes como paquete de stickers con la API oficial de WhatsApp. La API solo admite WebP, sin audio.
  3. **WhatsApp Web embebido (no oficial):** envía el sticker con sonido directamente. Ver la advertencia.

## Advertencia sobre la vía no oficial

WhatsApp no tiene una API pública para que otras apps creen stickers con sonido ([WhatsApp/stickers#1163](https://github.com/WhatsApp/stickers/issues/1163)). La opción 3 abre WhatsApp Web dentro de la app y usa módulos internos de su cliente. Es un cliente no oficial: puede dejar de funcionar cuando WhatsApp actualice su web y WhatsApp podría restringir la cuenta que lo use. Úsala solo con tu propia cuenta, bajo tu responsabilidad.

Los audios de myinstants son para uso personal; muchos tienen derechos de autor.

## Compilar

```bash
flutter pub get
flutter build ios --release     # firma con tu propio equipo de Apple
```

Necesita Flutter 3.50 o superior. En iOS el mínimo es 15.

Para vincular WhatsApp Web desde el mismo teléfono la app reproduce un silencio en bucle y declara el modo de audio en segundo plano; sin eso iOS suspende el WebView y la vinculación se cuelga.

## Estado

Probado en un iPhone 15 Pro Max. Android sin compilar todavía.
