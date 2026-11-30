import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'main.dart';
import 'maker.dart';
import 'pack.dart';
import 'waweb.dart';
import 'photo.dart';
import 'myinstants.dart';

class Editor extends StatefulWidget {
  final Instant instant;
  const Editor({super.key, required this.instant});
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  final player = AudioPlayer();
  double total = 5, start = 0, len = 3;
  String? image;
  bool busy = false;
  String? error;
  bool done = false;
  String? saved;

  @override
  void initState() {
    super.initState();
    (widget.instant.url.startsWith('/') ? player.setFilePath(widget.instant.url) : player.setUrl(widget.instant.url)).then((d) {
      if (d != null && mounted) {
        setState(() {
          total = d.inMilliseconds / 1000;
          len = total < 3 ? total : 3;
        });
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Future<void> _preview() async {
    await player.setClip(
        start: Duration(milliseconds: (start * 1000).round()),
        end: Duration(milliseconds: ((start + len) * 1000).round()));
    await player.seek(Duration.zero);
    player.play();
  }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (f == null || !mounted) return;
    final edited = await editPhoto(context, f.path);
    if (mounted) setState(() => image = edited ?? f.path);
  }

  Future<void> _editAgain() async {
    final edited = await editPhoto(context, image!);
    if (edited != null && mounted) setState(() => image = edited);
  }

  Future<void> _savePack() async {
    setState(() {
      busy = true;
      error = null;
      saved = null;
    });
    try {
      await Pack.add(image!);
      saved = 'guardado en mi paquete (${(await Pack.list()).length})';
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  File? last;

  Future<File> _build() async {
    last = await Maker.make(
        audioUrl: widget.instant.url,
        imagePath: image!,
        start: start,
        seconds: len,
        name: widget.instant.name);
    return last!;
  }

  Future<void> _export() async {
    setState(() {
      busy = true;
      done = false;
      error = null;
    });
    try {
      final f = await _build();
      if (!await Gal.hasPermission(toAlbum: true)) await Gal.requestPermission(toAlbum: true);
      await Gal.putVideo(f.path, album: 'Sonisticker');
      done = true;
      if (mounted) await _guide();
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _guide() => showDialog(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: const Color(0xFF1B1B1D),
          shape: const RoundedRectangleBorder(),
          title: const Text('Video guardado en tu galeria'),
          content: const Text(
              'WhatsApp no deja que otras apps creen stickers con sonido, asi que el ultimo paso es dentro de WhatsApp:\n\n'
              '1. Abre un chat\n'
              '2. Toca el icono de stickers\n'
              '3. Toca Crear\n'
              '4. Elige el ultimo video (album Sonisticker)\n'
              '5. Toca el boton de sonido y guardalo'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('cerrar')),
            TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  launchUrl(Uri.parse('whatsapp://'), mode: LaunchMode.externalApplication);
                },
                child: const Text('abrir whatsapp', style: TextStyle(color: acid))),
          ],
        ),
      );

  Future<void> _sendChat() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final f = await _build();
      await SharePlus.instance.share(ShareParams(files: [XFile(f.path, mimeType: 'video/mp4')]));
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final maxStart = (total - len).clamp(0.0, total);
    return Scaffold(
      appBar: AppBar(backgroundColor: ink, elevation: 0, title: Text(widget.instant.name, style: const TextStyle(fontSize: 16))),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          GestureDetector(
            onTap: _pick,
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                color: const Color(0xFF1B1B1D),
                child: image == null
                    ? const Center(child: Text('elegir imagen', style: TextStyle(color: acid, fontSize: 18)))
                    : Image.file(File(image!), fit: BoxFit.cover),
              ),
            ),
          ),
          if (image != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _editAgain, child: const Text('editar imagen', style: TextStyle(color: acid))),
            ),
          const SizedBox(height: 8),
          Text('inicio ${start.toStringAsFixed(1)} s', style: const TextStyle(color: paper)),
          Slider(value: start.clamp(0, maxStart), max: maxStart == 0 ? 1 : maxStart, onChanged: maxStart == 0 ? null : (v) => setState(() => start = v)),
          Text('duracion ${len.toStringAsFixed(1)} s', style: const TextStyle(color: paper)),
          Slider(
              value: len,
              min: 0.5,
              max: total < 5 ? total.clamp(0.6, 5) : 5,
              onChanged: (v) => setState(() {
                    len = v;
                    if (start > total - len) start = (total - len).clamp(0, total);
                  })),
          const SizedBox(height: 20),
          if (error != null) Text(error!, style: const TextStyle(color: acid, fontSize: 12)),
          if (saved != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(saved!, style: const TextStyle(color: acid, fontSize: 12))),
          Row(children: [
            Expanded(child: OutlinedButton(onPressed: _preview, style: _outline, child: const Text('escuchar'))),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: image == null || busy ? null : _export,
                style: FilledButton.styleFrom(
                    backgroundColor: acid, foregroundColor: ink, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 18)),
                child: Text(busy ? 'creando' : 'guardar y abrir whatsapp'),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: image == null || busy ? null : _sendChat,
            style: _outline,
            child: const Text('enviar a un chat (video con sonido)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: image == null || busy ? null : _savePack,
            style: _outline,
            child: const Text('guardar en mi paquete (sin sonido)'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: image == null || busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => WaWebPage(audioUrl: widget.instant.url, imagePath: image!, start: start, len: len))),
            style: _outline,
            child: const Text('sticker con sonido por whatsapp web (no oficial)'),
          ),
        ])),
      ),
    );
  }

  ButtonStyle get _outline => OutlinedButton.styleFrom(
      foregroundColor: paper, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 18), side: const BorderSide(color: paper));
}
