import 'dart:io';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'editor.dart';
import 'main.dart';
import 'myinstants.dart';

/// Audios propios del usuario, guardados como mp3 en el almacenamiento de la app.
class MyAudios {
  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/audios');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Future<List<Instant>> list() async {
    final files = (await _dir()).listSync().whereType<File>().where((f) => f.path.endsWith('.mp3')).toList();
    files.sort((a, b) => b.path.compareTo(a.path)); // mas nuevos primero
    return [
      for (final f in files)
        Instant(f.uri.pathSegments.last.replaceFirst(RegExp(r'^\d+__'), '').replaceFirst(RegExp(r'\.mp3$'), '').replaceAll('_', ' '), f.path)
    ];
  }

  static Future<void> remove(String path) async {
    final f = File(path);
    if (f.existsSync()) f.deleteSync();
  }

  static Future<void> _ffmpeg(String cmd, String fail) async {
    final s = await FFmpegKit.execute(cmd);
    if (!ReturnCode.isSuccess(await s.getReturnCode())) throw Exception(fail);
  }

  /// Elige un audio (archivo o video), lo convierte a mp3, deja elegir el tramo y lo guarda.
  static Future<Instant?> import(BuildContext context, {required bool fromVideo}) async {
    String src, suggested;
    if (fromVideo) {
      final v = await ImagePicker().pickVideo(source: ImageSource.gallery);
      if (v == null) return null;
      src = v.path;
      suggested = 'Audio de video';
    } else {
      final f = await FilePicker.pickFile(type: FileType.audio);
      if (f == null || f.path == null) return null;
      src = f.path!;
      suggested = f.name.replaceAll(RegExp(r'\.[^.]+$'), '');
    }
    final tmp = await getTemporaryDirectory();
    final full = File('${tmp.path}/import_full.mp3');
    if (full.existsSync()) full.deleteSync();
    await _ffmpeg('-y -i "$src" -vn -ac 2 -ar 44100 -c:a libmp3lame -q:a 4 "${full.path}"', 'ese archivo no tiene audio que se pueda usar');
    if (!full.existsSync() || full.lengthSync() == 0) throw Exception('ese archivo no tiene audio que se pueda usar');

    final probe = AudioPlayer();
    final dur = await probe.setFilePath(full.path);
    await probe.dispose();
    final total = (dur?.inMilliseconds ?? 0) / 1000;
    if (total <= 0) throw Exception('no se pudo leer la duracion del audio');
    if (!context.mounted) return null;

    final pick = await showDialog<_Trim>(context: context, barrierDismissible: false, builder: (_) => _TrimDialog(file: full, total: total, name: suggested));
    if (pick == null) return null;

    final safe = pick.name.trim().isEmpty ? 'audio' : pick.name.trim().replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final out = File('${(await _dir()).path}/${DateTime.now().millisecondsSinceEpoch}__$safe.mp3');
    await _ffmpeg('-y -ss ${pick.start.toStringAsFixed(2)} -t ${(pick.end - pick.start).toStringAsFixed(2)} -i "${full.path}" -c:a libmp3lame -q:a 4 "${out.path}"', 'no se pudo guardar el audio');
    return Instant(pick.name.trim().isEmpty ? 'audio' : pick.name.trim(), out.path);
  }
}

class _Trim {
  final double start, end;
  final String name;
  const _Trim(this.start, this.end, this.name);
}

class _TrimDialog extends StatefulWidget {
  final File file;
  final double total;
  final String name;
  const _TrimDialog({required this.file, required this.total, required this.name});
  @override
  State<_TrimDialog> createState() => _TrimDialogState();
}

class _TrimDialogState extends State<_TrimDialog> {
  final player = AudioPlayer();
  late RangeValues range = RangeValues(0, widget.total);
  late final name = TextEditingController(text: widget.name);

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    await player.setFilePath(widget.file.path);
    await player.setClip(start: Duration(milliseconds: (range.start * 1000).round()), end: Duration(milliseconds: (range.end * 1000).round()));
    await player.seek(Duration.zero);
    player.play();
  }

  @override
  Widget build(BuildContext context) {
    final len = range.end - range.start;
    return AlertDialog(
      backgroundColor: const Color(0xFF1B1B1D),
      shape: const RoundedRectangleBorder(),
      title: const Text('Elige la parte del audio'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'nombre')),
        const SizedBox(height: 16),
        Text('${range.start.toStringAsFixed(1)} s a ${range.end.toStringAsFixed(1)} s   (${len.toStringAsFixed(1)} s de ${widget.total.toStringAsFixed(1)} s)', style: const TextStyle(color: paper, fontSize: 13)),
        RangeSlider(values: range, min: 0, max: widget.total, onChanged: (v) => setState(() => range = v)),
        TextButton(onPressed: _listen, child: const Text('escuchar tramo', style: TextStyle(color: acid))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('cancelar')),
        TextButton(
          onPressed: len < 0.3 ? null : () => Navigator.pop(context, _Trim(range.start, range.end, name.text)),
          child: const Text('guardar', style: TextStyle(color: acid)),
        ),
      ],
    );
  }
}

class MyAudiosPage extends StatefulWidget {
  const MyAudiosPage({super.key});
  @override
  State<MyAudiosPage> createState() => _MyAudiosPageState();
}

class _MyAudiosPageState extends State<MyAudiosPage> {
  List<Instant> items = [];
  String? error;
  final preview = AudioPlayer();
  String? playing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    preview.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final l = await MyAudios.list();
    if (mounted) setState(() => items = l);
  }

  Future<void> _import(bool fromVideo) async {
    setState(() => error = null);
    try {
      final it = await MyAudios.import(context, fromVideo: fromVideo);
      if (it != null) await _load();
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _play(Instant it) async {
    if (playing == it.url) {
      await preview.stop();
      setState(() => playing = null);
      return;
    }
    await preview.setFilePath(it.url);
    setState(() => playing = it.url);
    await preview.play();
    if (mounted) setState(() => playing = null);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(backgroundColor: ink, elevation: 0, title: const Text('mis audios', style: TextStyle(fontSize: 16))),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: Row(children: [
            Expanded(child: OutlinedButton(onPressed: () => _import(false), style: _outline, child: const Text('importar audio'))),
            const SizedBox(width: 10),
            Expanded(child: OutlinedButton(onPressed: () => _import(true), style: _outline, child: const Text('de un video'))),
          ]),
        ),
        if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: Text(error!, style: const TextStyle(color: acid, fontSize: 12))),
        Expanded(
          child: items.isEmpty
              ? const Center(child: Text('vacio. importa un audio o saca el sonido de un video', style: TextStyle(color: Colors.white54)))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final it = items[i];
                    return Dismissible(
                      key: ValueKey(it.url),
                      direction: DismissDirection.endToStart,
                      background: Container(color: const Color(0xFF3A1B1B), alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), child: const Text('borrar')),
                      onDismissed: (_) async {
                        await MyAudios.remove(it.url);
                        _load();
                      },
                      child: InkWell(
                        onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Editor(instant: it))),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF242426)))),
                          child: Row(children: [
                            Expanded(child: Text(it.name, style: const TextStyle(fontSize: 16, color: paper))),
                            TextButton(onPressed: () => _play(it), child: Text(playing == it.url ? 'parar' : 'escuchar', style: const TextStyle(color: acid))),
                          ]),
                        ),
                      ),
                    );
                  },
                ),
        ),
        const Padding(padding: EdgeInsets.all(14), child: Text('desliza hacia la izquierda para borrar', style: TextStyle(color: Colors.white38, fontSize: 11))),
      ]),
    );
  }

  ButtonStyle get _outline => OutlinedButton.styleFrom(foregroundColor: paper, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: paper));
}
