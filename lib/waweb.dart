import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'main.dart';
import 'sound_sticker.dart';

const _desktopUA =
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15';

// Una sola instancia nativa de WhatsApp Web mientras la app viva: salir y volver a entrar no recarga ni cierra la sesion.
final InAppWebViewKeepAlive _waKeepAlive = InAppWebViewKeepAlive();

/// Envio de un sticker con sonido a traves de WhatsApp Web embebido (cliente NO oficial).
class WaWebPage extends StatefulWidget {
  final String audioUrl, imagePath;
  final double start, len;
  const WaWebPage({super.key, required this.audioUrl, required this.imagePath, required this.start, required this.len});
  @override
  State<WaWebPage> createState() => _WaWebPageState();
}

class _WaWebPageState extends State<WaWebPage> {
  InAppWebViewController? c;
  String? bridge, probe;
  final consoleLog = <String>[];
  SoundSticker? built;
  Timer? poll;
  final keepAlive = AudioPlayer();
  bool accepted = false, ready = false, sending = false;
  String status = 'preparando el sticker';
  String? error, result;

  @override
  void initState() {
    super.initState();
    _keepAlive();
    rootBundle.loadString('assets/wa/probe.js').then((s) => probe = s);
    rootBundle.loadString('assets/wa/bridge.js').then((s) => setState(() => bridge = s));
    SoundSticker.build(audioUrl: widget.audioUrl, imagePath: widget.imagePath, start: widget.start, seconds: widget.len).then((b) {
      if (mounted) setState(() => built = b);
    }).catchError((e) {
      if (mounted) setState(() => error = '$e');
    });
    poll = Timer.periodic(const Duration(seconds: 2), (_) async {
      final v = await c?.evaluateJavascript(source: 'window.__sonisticker ? window.__sonisticker.ready() : false');
      if (mounted && v is bool && v != ready) setState(() => ready = v);
    });
  }

  // Mantiene la app viva en segundo plano (silencio en bucle) para que WhatsApp Web no pierda la conexion
  // mientras vas a WhatsApp a introducir el codigo.
  Future<void> _keepAlive() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration(
        avAudioSessionCategory: AVAudioSessionCategory.playback,
        avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.mixWithOthers,
      ));
      await keepAlive.setAsset('assets/wa/silence.wav');
      await keepAlive.setLoopMode(LoopMode.one);
      await keepAlive.play();
    } catch (e) {
      consoleLog.add('keepalive: $e');
    }
  }

  @override
  void dispose() {
    keepAlive.dispose();
    poll?.cancel();
    super.dispose();
  }

  Future<void> _send(String target, {bool audio = true}) async {
    final b = built;
    if (b == null || c == null) return;
    setState(() {
      sending = true;
      error = null;
      result = null;
    });
    try {
      final r = await c!.callAsyncJavaScript(
        functionBody: 'return await window.__sonisticker.send(webp, ogg, secs, target, withAudio);',
        arguments: {'webp': base64Encode(b.webp), 'ogg': base64Encode(b.ogg), 'secs': b.seconds, 'target': target, 'withAudio': audio},
      );
      if (r?.error != null) throw Exception(r!.error);
      final j = jsonDecode('${r?.value}') as Map;
      if (j['ok'] == true) {
        result = j['hasAudio'] == true
            ? (j['withAudio'] == true ? 'enviado con sonido. si no suena en WhatsApp, avisame' : 'enviado SIN audio (prueba)')
            : 'enviado, pero WhatsApp parece haber quitado el audio';
      } else {
        error = '${j['error']}${j['log'] != null && '${j['error']}'.contains('log') == false ? '\n${j['log']}' : ''}';
        await Clipboard.setData(ClipboardData(text: error!));
      }
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => sending = false);
  }

  Future<void> _phoneLogin() async {
    final r = await c?.evaluateJavascript(source: '''
      (() => {
        const re = /phone number|n[uú]mero de tel[eé]fono|numero de telefono/i;
        const els = Array.from(document.querySelectorAll('a,button,[role=button],div,span'));
        const hit = els.filter(e => re.test(e.textContent || '') && (e.textContent || '').length < 80)
                       .sort((a, b) => a.textContent.length - b.textContent.length)[0];
        if (!hit) return 'no';
        hit.click();
        return 'ok';
      })()
    ''');
    if (mounted && r != 'ok') setState(() => error = 'no encontre la opcion. toca "iniciar sesion con numero de telefono" debajo del QR, o recarga');
  }

  Future<void> _diagnose() async {
    final r = await c?.evaluateJavascript(source: 'window.__sonisticker ? window.__sonisticker.diagnose() : "puente no cargado"');
    final lg = await c?.evaluateJavascript(source: '(window.__ss_log || []).slice(-40).join("\\n")');
    if (!mounted) return;
    final text = 'modulos: $r\n\nregistro:\n$lg\n\nconsola:\n${consoleLog.reversed.take(15).toList().reversed.join("\n")}';
    await Clipboard.setData(ClipboardData(text: text));
    showDialog(
        context: context,
        builder: (_) => AlertDialog(
              backgroundColor: const Color(0xFF1B1B1D),
              shape: const RoundedRectangleBorder(),
              title: const Text('modulos de WhatsApp Web'),
              content: SingleChildScrollView(child: Text('(copiado al portapapeles)\n\n$text', style: const TextStyle(fontSize: 10))),
            ));
  }

  @override
  Widget build(BuildContext context) {
    if (!accepted) return _consent();
    final canSend = ready && built != null && !sending;
    return Scaffold(
      appBar: AppBar(backgroundColor: ink, elevation: 0, title: const Text('WhatsApp Web', style: TextStyle(fontSize: 16)), actions: [
        TextButton(onPressed: () => c?.reload(), child: const Text('recargar', style: TextStyle(color: Colors.white54, fontSize: 12))),
        TextButton(onPressed: _diagnose, child: const Text('diagnostico', style: TextStyle(color: Colors.white54, fontSize: 12))),
      ]),
      body: Column(children: [
        Expanded(
          child: bridge == null
              ? const SizedBox()
              : InAppWebView(
                  keepAlive: _waKeepAlive,
                  initialUrlRequest: URLRequest(url: WebUri('https://web.whatsapp.com/')),
                  initialSettings: InAppWebViewSettings(
                    userAgent: _desktopUA,
                    preferredContentMode: UserPreferredContentMode.DESKTOP,
                    javaScriptEnabled: true,
                    allowsInlineMediaPlayback: true,
                    mediaPlaybackRequiresUserGesture: false,
                    isInspectable: true,
                    incognito: false,
                    cacheEnabled: true,
                    domStorageEnabled: true,
                  ),
                  initialUserScripts: UnmodifiableListView([
                    if (probe != null) UserScript(source: probe!, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START),
                    UserScript(source: bridge!, injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END),
                  ]),
                  onWebViewCreated: (ctrl) => c = ctrl,
                  onConsoleMessage: (_, m) {
                    if (m.messageLevel == ConsoleMessageLevel.ERROR || m.messageLevel == ConsoleMessageLevel.WARNING) {
                      consoleLog.add('${m.messageLevel}: ${m.message}'.substring(0, ('${m.messageLevel}: ${m.message}').length.clamp(0, 240)));
                      if (consoleLog.length > 80) consoleLog.removeAt(0);
                    }
                  },
                  onReceivedError: (_, req, err) => consoleLog.add('net-error ${req.url.host}: ${err.description}'),
                  onReceivedHttpError: (_, req, res) => consoleLog.add('http-${res.statusCode} ${req.url.host}${req.url.path}'),
                ),
        ),
        Container(
          color: ink,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: SafeArea(
            top: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(
                error ??
                    result ??
                    (built == null
                        ? status
                        : ready
                            ? 'listo. abre el chat de destino y envia'
                            : 'no escanees el QR. toca "vincular con numero de telefono", pon tu numero, y en WhatsApp: ajustes > dispositivos vinculados > vincular > con numero de telefono, e ingresa el codigo'),
                style: TextStyle(color: error != null ? acid : paper, fontSize: 12),
              ),
              if (!ready)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(onPressed: _phoneLogin, style: _outline, child: const Text('vincular con numero de telefono')),
                ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: canSend ? () => _send('active', audio: false) : null,
                  child: const Text('prueba: al chat abierto sin audio', style: TextStyle(color: Colors.white54, fontSize: 12)),
                ),
              ),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: canSend ? () => _send('self') : null, style: _outline, child: const Text('a mi chat'))),
                const SizedBox(width: 10),
                Expanded(
                    child: FilledButton(
                  onPressed: canSend ? () => _send('active') : null,
                  style: FilledButton.styleFrom(backgroundColor: acid, foregroundColor: ink, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 16)),
                  child: Text(sending ? 'enviando' : 'al chat abierto'),
                )),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }

  ButtonStyle get _outline => OutlinedButton.styleFrom(
      foregroundColor: paper, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 16), side: const BorderSide(color: paper));

  Widget _consent() => Scaffold(
        appBar: AppBar(backgroundColor: ink, elevation: 0),
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Antes de continuar', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: paper)),
            const SizedBox(height: 16),
            const Text(
                'Esta opcion no es oficial. WhatsApp no ofrece una forma publica de enviar stickers con sonido desde otra app, '
                'asi que Sonisticker abre WhatsApp Web dentro de la app y usa piezas internas de su cliente para subir el audio y enviar el sticker.\n\n'
                'Puede dejar de funcionar cuando WhatsApp actualice su web.\n\n'
                'Es un cliente no oficial: WhatsApp podria restringir tu cuenta. Usala solo con tu propia cuenta y bajo tu responsabilidad.\n\n'
                'Tu sesion queda guardada en este telefono, como en un navegador. No se envia a ningun servidor de Sonisticker.',
                style: TextStyle(color: paper, height: 1.4)),
            const Spacer(),
            FilledButton(
              onPressed: () => setState(() => accepted = true),
              style: FilledButton.styleFrom(backgroundColor: acid, foregroundColor: ink, shape: const RoundedRectangleBorder(), padding: const EdgeInsets.symmetric(vertical: 18)),
              child: const Text('entiendo, continuar'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: _outline,
              child: const Text('cancelar'),
            ),
          ]),
        ),
      );
}
