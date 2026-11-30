import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;

class Instant {
  final String name;
  final String url;
  const Instant(this.name, this.url);
}

class Myinstants {
  static const _base = 'https://www.myinstants.com';
  static const _ua = {'User-Agent': 'Mozilla/5.0 (Linux; Android 14) Sonisticker'};
  static final _play = RegExp(r"play\('([^']+)'");

  static Future<List<Instant>> memes({int page = 1}) =>
      _fetch('$_base/es/categories/memes/us/?page=$page');

  static Future<List<Instant>> search(String q, {int page = 1}) =>
      _fetch('$_base/es/search/?name=${Uri.encodeQueryComponent(q)}&page=$page');

  static Future<List<Instant>> _fetch(String url) async {
    final r = await http.get(Uri.parse(url), headers: _ua);
    if (r.statusCode != 200) throw Exception('myinstants ${r.statusCode}');
    final doc = html.parse(r.body);
    final out = <Instant>[];
    for (final box in doc.querySelectorAll('.instant')) {
      final btn = box.querySelector('button[onclick^="play"]');
      final link = box.querySelector('.instant-link');
      final m = _play.firstMatch(btn?.attributes['onclick'] ?? '');
      if (m == null || link == null) continue;
      out.add(Instant(link.text.trim(), '$_base${m.group(1)}'));
    }
    return out;
  }

  static Future<List<int>> download(String url) async {
    final r = await http.get(Uri.parse(url), headers: _ua);
    if (r.statusCode != 200) throw Exception('audio ${r.statusCode}');
    return r.bodyBytes;
  }
}
