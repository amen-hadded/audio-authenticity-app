import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../services/server_service.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Pro Audio Analysis',
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: ColorScheme.dark(
          primary: Colors.blue.shade400,
          secondary: Colors.tealAccent,
          surface: const Color(0xFF1E1E1E),
          error: Colors.redAccent,
        ),
      ),
      home: const AnalysisScreen(),
    );
  }
}

class AnalysisScreen extends StatefulWidget {
  const AnalysisScreen({super.key});
  @override
  // ignore: library_private_types_in_public_api
  _AnalysisScreenState createState() => _AnalysisScreenState();
}

class _AnalysisScreenState extends State<AnalysisScreen>
    with SingleTickerProviderStateMixin {
  bool _isAnalyzing = true;
  String _result = "";
  String _errorMessage = "";
  double _confidenceScore = 0.0;
  String _uploadedFilename = "NomFichier.mp3";
  late AnimationController _animationController;
  bool _hasRunAnalysis = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.isNotEmpty) {
      setState(() {
        _uploadedFilename = args;
      });
    }

    if (!_hasRunAnalysis) {
      _hasRunAnalysis = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _performAnalysis();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
  }

  Future<void> _performAnalysis() async {
    try {
      if (kDebugMode) {
        print('Starting analysis for: $_uploadedFilename');
      }

      if (_isAudioFile(_uploadedFilename)) {
        final serverUrl =
            Provider.of<ServerService>(context, listen: false).serverUrl;
        final uri = Uri.parse('$serverUrl/analyze');

        final response = await http.post(
          uri,
          headers: {"Content-Type": "application/json"},
          body: jsonEncode({"filename": _uploadedFilename}),
        );

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final result = data["result"].toString().toLowerCase();
          final score = data["score"];

          // Simuler un score de confiance si le serveur n'en fournit pas
          final confidence = data["confidence"] != null
              ? (data["confidence"] as num).toDouble()
              : (score);

          setState(() {
            _isAnalyzing = false;
            _result =
                result == "fake" ? "Deepfake détecté" : "Audio authentique";
            _confidenceScore = confidence;
          });
        } else {
          setState(() {
            _isAnalyzing = false;
            _errorMessage = "Erreur serveur: code ${response.statusCode}";
          });
        }
      } else {
        setState(() {
          _isAnalyzing = false;
          _errorMessage =
              "Format non supporté. Nous acceptons uniquement les fichiers .mp3 et .wav";
        });
      }
    } catch (e) {
      setState(() {
        _isAnalyzing = false;
        _errorMessage = "Erreur lors de l'analyse : $e";
      });
    } finally {
      _animationController.stop();
    }
  }

  bool _isAudioFile(String filename) {
    final lowerFilename = filename.toLowerCase();
    return lowerFilename.endsWith('.mp3') ||
        lowerFilename.endsWith('.wav') ||
        lowerFilename.endsWith('.m4a') ||
        lowerFilename.endsWith('.aac');
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  Future<void> _handleContinue() async {
    if (_result == "Deepfake détecté") {
      final bool? proceed = await showDialog<bool>(
        context: context,
        builder: (context) => _buildWarningDialog(),
      );

      if (proceed == true) {
        _navigateToWatermarking();
      }
    } else {
      _navigateToWatermarking();
    }
  }

  Widget _buildWarningDialog() {
    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      backgroundColor: const Color(0xFF1E1E1E),
      title: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              color: Theme.of(context).colorScheme.error, size: 28),
          const SizedBox(width: 12),
          const Expanded(
            child: Text(
              "Attention: Deepfake détecté",
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.white, // Amélioration du contraste
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Cet audio a été identifié comme un deepfake avec une confiance de ${(_confidenceScore * 100).toStringAsFixed(1)}%.",
            style: const TextStyle(
              fontSize: 16,
              color: Colors.white, // Amélioration du contraste
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            "Voulez-vous continuer vers l'interface suivante ?",
            style: TextStyle(
              fontSize: 15,
              color: Colors.white, // Amélioration du contraste
            ),
          ),
        ],
      ),
      actions: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center, // Centrer les boutons
          children: [
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(false),
              icon: const Icon(Icons.cancel_outlined),
              label: const Text("Annuler"),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
            const SizedBox(width: 16), // Espacement entre les boutons
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text("Continuer"),
              style: FilledButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ],
        ),
      ],
      actionsPadding: const EdgeInsets.all(16),
    );
  }

  void _navigateToWatermarking() {
    Navigator.pushNamed(
      context,
      '/watermarking',
      arguments: _uploadedFilename,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.blue.shade800,
              Colors.blue.shade500,
            ],
            stops: const [0.2, 0.9],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(scale: animation, child: child),
                  ),
                  child: _isAnalyzing
                      ? _buildAnalyzingUI()
                      : _errorMessage.isNotEmpty
                          ? _buildErrorUI()
                          : _buildResultUI(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            iconSize: 22,
            color: Colors.white,
          ),
          const SizedBox(width: 8),
          const Text(
            "Analyse Audio",
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAnalyzingUI() {
    return Center(
      key: const ValueKey('analyzing'),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            RotationTransition(
              turns: _animationController,
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    // ignore: deprecated_member_use
                    color: Colors.white.withOpacity(0.8),
                    width: 3,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: CircularProgressIndicator(
                    strokeWidth: 5,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.tealAccent,
                    ),
                    // ignore: deprecated_member_use
                    backgroundColor: Colors.white.withOpacity(0.3),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 40),
            const Text(
              "Analyse en cours...",
              style: TextStyle(
                fontSize: 24,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            _buildFileInfoCard(),
            const SizedBox(height: 24),
            Text(
              "Recherche de modèles sonores artificiels",
              style: TextStyle(
                fontSize: 16,
                // ignore: deprecated_member_use
                color: Colors.white.withOpacity(0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorUI() {
    return Center(
      key: const ValueKey('error'),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 70,
              color: Colors.white,
            ),
            const SizedBox(height: 24),
            const Text(
              "Erreur d'analyse",
              style: TextStyle(
                fontSize: 24,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _errorMessage,
              style: TextStyle(
                fontSize: 16,
                // ignore: deprecated_member_use
                color: Colors.white.withOpacity(0.9),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 40),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _isAnalyzing = true;
                  _errorMessage = "";
                });
                _performAnalysis();
              },
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                "Réessayer",
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: Colors.blue.shade700,
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultUI() {
    final isAuthentic = _result == "Audio authentique";

    return Center(
      key: const ValueKey('result'),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildResultCard(isAuthentic),
            const SizedBox(height: 32),
            _buildFileInfoCard(),
            const SizedBox(height: 40),
            _buildActionButtons(),
          ],
        ),
      ),
    );
  }

  Widget _buildResultCard(bool isAuthentic) {
    final iconData =
        isAuthentic ? Icons.verified_rounded : Icons.gpp_bad_rounded;
    final bgColor = isAuthentic
        // ignore: deprecated_member_use
        ? const Color(0xFF1A4D80).withOpacity(0.85)
        // ignore: deprecated_member_use
        : const Color(0xFF7A1C1C).withOpacity(0.85);
    final iconColor = isAuthentic ? Colors.greenAccent : Colors.redAccent;

    return Card(
      elevation: 8,
      shadowColor: Colors.black26,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      color: bgColor,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              iconData,
              size: 80,
              color: iconColor,
            ),
            const SizedBox(height: 24),
            Text(
              _result,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            _buildConfidenceIndicator(isAuthentic),
          ],
        ),
      ),
    );
  }

  Widget _buildConfidenceIndicator(bool isAuthentic) {
    final confidence = _confidenceScore;
    final indicatorColor = isAuthentic ? Colors.greenAccent : Colors.redAccent;

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              "Niveau de confiance: ",
              style: TextStyle(
                fontSize: 16,
                // ignore: deprecated_member_use
                color: Colors.white.withOpacity(0.9),
              ),
            ),
            Text(
              "${(confidence * 100).toStringAsFixed(1)}%",
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Barre de progression
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: confidence,
            // ignore: deprecated_member_use
            backgroundColor: Colors.white.withOpacity(0.3),
            color: indicatorColor,
            minHeight: 8,
          ),
        ),
      ],
    );
  }

  Widget _buildFileInfoCard() {
    // Extraire le nom du fichier sans le chemin complet et supprimer les 44 premiers caractères
    String filename = _uploadedFilename.split('/').last;
    if (filename.length > 44) {
      filename = filename.substring(44);
    }

    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      // ignore: deprecated_member_use
      color: Colors.white.withOpacity(0.15),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        child: Row(
          children: [
            Icon(
              Icons.audio_file_rounded,
              size: 40,
              // ignore: deprecated_member_use
              color: Colors.white.withOpacity(0.9),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Fichier audio",
                    style: TextStyle(
                      fontSize: 14,
                      // ignore: deprecated_member_use
                      color: Colors.white.withOpacity(0.7),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    filename,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons() {
    return Column(
      children: [
        FilledButton.icon(
          onPressed: _handleContinue,
          icon: const Icon(Icons.arrow_forward_rounded),
          label: const Text(
            "Continuer",
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.white,
            foregroundColor: Colors.blue.shade700,
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            minimumSize: const Size(240, 54),
          ),
        ),
        //const SizedBox(height: 16),
        //OutlinedButton.icon(
        //onPressed: _navigateToRecupererWatermark,
        //icon: const Icon(Icons.water_drop_outlined),
        // label: const Text(
        // "Récupérer Watermark",
        //style: TextStyle(
        //fontSize: 16,
        //fontWeight: FontWeight.w600,
        // ),
        //),
        //style: OutlinedButton.styleFrom(
        //foregroundColor: Colors.white,
        //side: const BorderSide(color: Colors.white, width: 2),
        //padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 16),
        //shape: RoundedRectangleBorder(
        //borderRadius: BorderRadius.circular(16),
        //),
        //minimumSize: const Size(240, 54),
        //),
        //),
      ],
    );
  }
}
