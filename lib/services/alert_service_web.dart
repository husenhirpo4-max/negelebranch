import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

web.AudioContext? _audioContext;

void _playTone(
  web.AudioContext ctx,
  double frequency,
  double startOffset,
  double duration,
) {
  final osc = ctx.createOscillator();
  final gain = ctx.createGain();
  osc.type = 'sine';
  osc.frequency.value = frequency;
  final start = ctx.currentTime + startOffset;
  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.exponentialRampToValueAtTime(0.35, start + 0.02);
  gain.gain.exponentialRampToValueAtTime(0.0001, start + duration);
  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(start);
  osc.stop(start + duration + 0.05);
}

Future<void> alertPlayChime() async {
  try {
    _audioContext ??= web.AudioContext();
    final ctx = _audioContext!;
    if (ctx.state == 'suspended') {
      await ctx.resume().toDart;
    }
    // Two-note pleasant chime (E5 -> A5)
    _playTone(ctx, 659.25, 0.0, 0.35);
    _playTone(ctx, 880.0, 0.18, 0.5);
  } catch (_) {}
}

bool alertSpeechSupported() {
  try {
    return globalContext.has('speechSynthesis') &&
        globalContext.has('SpeechSynthesisUtterance');
  } catch (_) {
    return false;
  }
}

Future<void> alertSpeak(String text) async {
  try {
    if (!alertSpeechSupported() || text.trim().isEmpty) return;
    final synth = globalContext['speechSynthesis'] as JSObject;
    final ctor = globalContext['SpeechSynthesisUtterance'] as JSFunction;
    final utterance = ctor.callAsConstructor<JSObject>(text.toJS);
    utterance['rate'] = 1.0.toJS;
    utterance['pitch'] = 1.0.toJS;
    utterance['volume'] = 1.0.toJS;
    synth.callMethod('cancel'.toJS);
    synth.callMethod('speak'.toJS, utterance);
  } catch (_) {}
}

Future<void> alertStopSpeaking() async {
  try {
    if (!alertSpeechSupported()) return;
    final synth = globalContext['speechSynthesis'] as JSObject;
    synth.callMethod('cancel'.toJS);
  } catch (_) {}
}

bool browserNotificationsSupported() {
  try {
    return globalContext.has('Notification');
  } catch (_) {
    return false;
  }
}

Future<bool> browserRequestNotificationPermission() async {
  try {
    if (!browserNotificationsSupported()) return false;
    final ctor = globalContext['Notification'] as JSObject;
    final current = (ctor['permission'] as JSString?)?.toDart ?? 'default';
    if (current == 'granted') return true;
    if (current == 'denied') return false;
    final result =
        await (ctor.callMethod('requestPermission'.toJS) as JSPromise<JSAny?>)
            .toDart;
    return (result as JSString?)?.toDart == 'granted';
  } catch (_) {
    return false;
  }
}

Future<bool> browserShowNotification(String title, String body) async {
  try {
    if (!browserNotificationsSupported()) return false;
    final granted = await browserRequestNotificationPermission();
    if (!granted) return false;
    final ctor = globalContext['Notification'] as JSFunction;
    final options = JSObject();
    options['body'] = body.toJS;
    ctor.callAsConstructor<JSObject>(title.toJS, options);
    return true;
  } catch (_) {
    return false;
  }
}
