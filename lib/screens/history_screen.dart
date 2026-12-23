// lib/screens/history_screen.dart
import 'package:flutter/material.dart';

class HistoryScreen extends StatelessWidget {
  // Exemple de données d'historique
  final List<Map<String, String>> historyItems = [
    {"date": "2025-02-01", "result": "Authentique"},
    {"date": "2025-02-03", "result": "Deepfake détecté"},
  ];

  HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Historique"),
      ),
      body: ListView.builder(
        itemCount: historyItems.length,
        itemBuilder: (context, index) {
          final item = historyItems[index];
          return ListTile(
            leading: Icon(Icons.history),
            title: Text("Analyse du ${item['date']}"),
            subtitle: Text("Résultat: ${item['result']}"),
          );
        },
      ),
    );
  }
}
