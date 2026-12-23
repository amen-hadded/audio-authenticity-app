import 'package:flutter/material.dart';

class ServerService with ChangeNotifier {
  String _serverUrl = const String.fromEnvironment(
    'SERVER_URL',
    defaultValue: 'http://10.0.2.2:5000', // la machine hôte, vue de l'émulateur
  );

  String get serverUrl => _serverUrl;

  void updateServerUrl(String newUrl) {
    _serverUrl = newUrl;
    notifyListeners(); // Notifie les widgets écoutant les changements
  }
}
