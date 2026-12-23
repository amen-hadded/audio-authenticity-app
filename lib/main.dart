import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:audio_authenticity_app/screens/get.dart';
import 'package:audio_authenticity_app/screens/splash_screen.dart';
import 'package:audio_authenticity_app/screens/verifierB.dart';
import 'package:provider/provider.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/import_audio_screen.dart';
import 'screens/analysis_screen.dart';
import 'screens/watermarking_screen.dart';
import 'screens/blockchain_screen.dart';
import 'screens/history_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/register.dart';
import 'screens/verif_wat.dart';
import 'services/server_service.dart';
import 'package:audio_authenticity_app/firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => ServerService()), // Injection du service serveur
      ],
      child: const MonProjetFlutterApp(),
    ),
  );
}

class MonProjetFlutterApp extends StatelessWidget {
  const MonProjetFlutterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Vérification Deepfake',
      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),
      // Définition des routes nommées
      initialRoute: '/',
      routes: {
        '/': (context) => SplashScreen(),
        '/login': (context) => LoginScreen(),
        '/dashboard': (context) => DashboardScreen(),
        '/importAudio': (context) => AudioScreen(),
        '/analysis': (context) => AnalysisScreen(),
        '/watermarking': (context) => WatermarkingScreen(),
        '/blockchain': (context) => BlockchainScreen(),
        '/history': (context) => HistoryScreen(),
        '/settings': (context) => SettingsScreen(),
        '/register': (context) => RegisterScreen(),
        '/recupererW': (context) => WatermarkScreen(),
        '/getB': (context) => BlockchainDataScreen(),
        '/verifierB': (context) => BlockchainHashVerificationScreen(),
      },
    );
  }
}
