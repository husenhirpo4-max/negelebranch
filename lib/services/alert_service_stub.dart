import 'package:flutter/services.dart';

Future<void> alertPlayChime() async {
  try {
    await SystemSound.play(SystemSoundType.alert);
    await HapticFeedback.mediumImpact();
  } catch (_) {}
}

bool alertSpeechSupported() => false;

Future<void> alertSpeak(String text) async {}

Future<void> alertStopSpeaking() async {}

bool browserNotificationsSupported() => false;

Future<bool> browserRequestNotificationPermission() async => false;

Future<bool> browserShowNotification(String title, String body) async => false;
