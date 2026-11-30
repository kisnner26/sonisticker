import 'dart:io';
import 'package:flutter/material.dart';
import 'main.dart';
import 'pack.dart';

class Library extends StatefulWidget {
  const Library({super.key});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  List<File> files = [];
  bool busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final f = await Pack.list();
    if (mounted) setState(() => files = f);
  }

  Future<void> _export() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Pack.export();
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final ready = files.length >= Pack.minStickers;
    return Scaffold(
      appBar: AppBar(backgroundColor: ink, elevation: 0, title: const Text('mi paquete', style: TextStyle(fontSize: 16))),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${files.length} de ${Pack.maxStickers} stickers. Los paquetes de WhatsApp no llevan sonido; solo la imagen.',
              style: const TextStyle(color: paper, fontSize: 13)),
          const SizedBox(height: 14),
          Expanded(
            child: files.isEmpty
                ? const Center(child: Text('vacio. guarda stickers desde el editor', style: TextStyle(color: Colors.white54)))
                : GridView.builder(
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 8, crossAxisSpacing: 8),
                    itemCount: files.length,
                    itemBuilder: (c, i) => GestureDetector(
                      onLongPress: () async {
                        await Pack.remove(files[i]);
                        _load();
                      },
                      child: Container(color: const Color(0xFF1B1B1D), child: Image.file(files[i], fit: BoxFit.contain)),
                    ),
                  ),
          ),
          if (files.isNotEmpty) const Padding(padding: EdgeInsets.only(top: 8), child: Text('mantener pulsado para quitar', style: TextStyle(color: Colors.white38, fontSize: 11))),
          if (!ready) Padding(padding: const EdgeInsets.only(top: 8), child: Text('faltan ${Pack.minStickers - files.length} para poder agregarlo', style: const TextStyle(color: acid, fontSize: 12))),
          if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: const TextStyle(color: acid, fontSize: 12))),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: ready && !busy ? _export : null,
            style: FilledButton.styleFrom(backgroundColor: acid, foregroundColor: ink, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 18)),
            child: Text(busy ? 'abriendo whatsapp' : 'agregar paquete a whatsapp'),
          ),
        ]),
      ),
    );
  }
}
