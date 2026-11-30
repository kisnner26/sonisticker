import 'package:flutter/material.dart';
import 'package:material_ui/material_ui.dart' as material_ui;
import 'myinstants.dart';
import 'editor.dart';
import 'library.dart';
import 'my_audios.dart';

void main() => runApp(const App());

const ink = Color(0xFF0E0E0F);
const paper = Color(0xFFF2EEE6);
const acid = Color(0xFFD7FF3A);

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Sonisticker',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: ink,
          colorScheme: const ColorScheme.dark(primary: acid, surface: ink),
          fontFamily: 'Helvetica',
        ),
        localizationsDelegates: [...material_ui.GlobalMaterialLocalizations.delegates],
        home: const Home(),
      );
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _q = TextEditingController();
  final _scroll = ScrollController();
  final items = <Instant>[];
  int page = 1;
  bool loading = false, end = false;
  String? error;
  String query = '';

  @override
  void initState() {
    super.initState();
    _load(reset: true);
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _load();
    });
  }

  Future<void> _load({bool reset = false}) async {
    if (loading || (end && !reset)) return;
    if (reset) {
      items.clear();
      page = 1;
      end = false;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final r = query.isEmpty
          ? await Myinstants.memes(page: page)
          : await Myinstants.search(query, page: page);
      if (r.isEmpty) end = true;
      items.addAll(r);
      page++;
    } catch (e) {
      error = 'sin conexion o myinstants no responde';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Expanded(
                child: Text('SONI\nSTICKER',
                    style: TextStyle(fontSize: 44, height: .9, fontWeight: FontWeight.w900, color: paper, letterSpacing: -1)),
              ),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyAudiosPage())),
                child: const Text('mis audios', style: TextStyle(color: acid)),
              ),
              TextButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const Library())),
                child: const Text('mi paquete', style: TextStyle(color: acid)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (v) {
                query = v.trim();
                _load(reset: true);
              },
              decoration: InputDecoration(
                hintText: 'buscar sonido',
                filled: true,
                fillColor: const Color(0xFF1B1B1D),
                border: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide.none),
                suffixIcon: const Icon(Icons.search),
              ),
            ),
          ),
          if (error != null)
            Padding(padding: const EdgeInsets.all(20), child: Text(error!, style: const TextStyle(color: acid))),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemCount: items.length + (loading ? 1 : 0),
              itemBuilder: (c, i) {
                if (i >= items.length) {
                  return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                }
                final it = items[i];
                return InkWell(
                  onTap: () => Navigator.push(c, MaterialPageRoute(builder: (_) => Editor(instant: it))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFF242426)))),
                    child: Row(children: [
                      Expanded(child: Text(it.name, style: const TextStyle(fontSize: 16, color: paper))),
                      const Icon(Icons.arrow_forward, size: 18, color: acid),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
