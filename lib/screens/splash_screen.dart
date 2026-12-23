// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  late AnimationController _animationController;
  late Animation<double> _animation;
  late Animation<double> _fadeAnimation;

  // Indicateur pour savoir si l'interface est prête à être affichée
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();

    // Animation améliorée pour l'onde sonore
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: Curves.easeInOut,
      ),
    );

    // Animation de fondu pour le texte
    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.3, 1.0, curve: Curves.easeIn),
      ),
    );

    _animationController.repeat(reverse: true);

    // Simuler un temps de chargement initial (1 seconde)
    Timer(const Duration(milliseconds: 1000), () {
      if (mounted) {
        setState(() {
          _isLoaded = true;
        });

        // Après le chargement initial, démarrer le timer pour la navigation
        // Augmenté à 5 secondes pour bien apprécier l'animation
        _timer = Timer(const Duration(seconds: 5), _prepareForNavigation);
      }
    });
  }

  void _prepareForNavigation() {
    if (mounted) {
      // Arrêter l'animation répétée et déclencher une seule animation finale
      _animationController.stop();

      // Animation finale avant la transition
      _animationController.reset();
      _animationController.duration = const Duration(milliseconds: 800);
      _animationController.forward().then((_) {
        // Ajouter un court délai après l'animation finale
        Timer(const Duration(milliseconds: 200), _navigateToLogin);
      });
    }
  }

  void _navigateToLogin() {
    if (mounted) {
      Navigator.pushReplacementNamed(context, '/login');
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              const Color(0xFF1A2980), // Bleu profond
              const Color(0xFF26D0CE), // Turquoise
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: const [0.2, 0.9],
          ),
        ),
        child: AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return Stack(
              children: [
                // Particules d'ondes sonores en arrière-plan
                ...List.generate(
                  20,
                  (index) => Positioned(
                    left: size.width * (index / 20),
                    top: size.height *
                        (math.sin(index * 0.2 +
                                    _animation.value * math.pi * 2) *
                                0.1 +
                            0.5),
                    child: Opacity(
                      opacity: 0.1 + (index % 3) * 0.05,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),

                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // Logo d'onde sonore professionnel amélioré
                        SizedBox(
                          height: 160,
                          width: 160,
                          child: CustomPaint(
                            painter: EnhancedSoundWavePainter(
                              animationValue: _animation.value,
                            ),
                          ),
                        ),
                        const SizedBox(height: 30),
                        // Titre avec animation de fondu
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: const Text(
                            "SonicProof",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 46,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1.5,
                              shadows: [
                                Shadow(
                                  color: Color(0x66000000),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        // Sous-titre avec animation de fondu
                        FadeTransition(
                          opacity: _fadeAnimation,
                          child: const Text(
                            "Audio Authentication Solutions",
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              letterSpacing: 0.8,
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                        ),
                        const SizedBox(height: 50),
                        // Indicateur de chargement amélioré avec texte de statut
                        Column(
                          children: [
                            SizedBox(
                              width: 50,
                              height: 50,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  // Cercle externe
                                  SizedBox(
                                    width: 50,
                                    height: 50,
                                    child: CircularProgressIndicator(
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.white.withOpacity(0.8),
                                      ),
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  // Cercle interne pulsant
                                  Transform.scale(
                                    scale: 0.7 + _animation.value * 0.15,
                                    child: SizedBox(
                                      width: 35,
                                      height: 35,
                                      child: CircularProgressIndicator(
                                        value:
                                            _isLoaded ? _animation.value : null,
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          Colors.white,
                                        ),
                                        strokeWidth: 4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 15),
                            // Texte de chargement qui change selon l'état
                            AnimatedOpacity(
                              opacity: 1.0,
                              duration: const Duration(milliseconds: 300),
                              child: Text(
                                _isLoaded
                                    ? "Initialisation..."
                                    : "Chargement...",
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.8),
                                  fontSize: 14,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// Painter amélioré pour créer un effet d'onde sonore professionnel
class EnhancedSoundWavePainter extends CustomPainter {
  final double animationValue;

  EnhancedSoundWavePainter({required this.animationValue});

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // Peinture pour le cercle de base
    final circlePaint = Paint()
      ..color = Colors.white.withOpacity(0.1)
      ..style = PaintingStyle.fill;

    // Dessiner un cercle de base pour l'effet de halo
    canvas.drawCircle(
      Offset(centerX, centerY),
      size.width * 0.45,
      circlePaint,
    );

    // Peinture pour les barres d'onde sonore
    final Paint paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round;

    // Nombre total de barres
    const int barCount = 11;
    // Espace entre les barres
    final double barSpacing = size.width / (barCount + 1);

    // Dessiner des barres d'onde sonore plus nombreuses et dynamiques
    for (int i = 0; i < barCount; i++) {
      // Position x de la barre
      final x = barSpacing + i * barSpacing;

      // Calculer la hauteur de la barre en fonction de sa position et de l'animation
      // Utilisation de fonctions sinus pour créer un motif d'onde
      final double heightFactor;

      if (i == barCount ~/ 2) {
        // La barre centrale est toujours la plus haute
        heightFactor = 0.7 + 0.3 * animationValue;
      } else {
        // Les autres barres suivent un motif d'onde
        final double normalizedPos = i / (barCount - 1) * 2 * math.pi;
        heightFactor = 0.3 +
            0.5 * math.sin(normalizedPos + animationValue * math.pi * 2).abs();
      }

      // Hauteur de base qui varie selon la position (effet d'équaliseur)
      final baseHeight = size.height *
          0.7 *
          ((i % 3 == 0)
              ? 0.9
              : (i % 2 == 0)
                  ? 0.8
                  : 0.7);
      final double barHeight = baseHeight * heightFactor;

      // Dessiner la barre avec une hauteur animée
      _drawEnhancedSoundBar(canvas, x, centerY, barHeight, paint, i, barCount);
    }

    // Ajouter un halo lumineux au centre
    final Paint glowPaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15);

    canvas.drawCircle(
        Offset(centerX, centerY), 20 * (0.8 + 0.2 * animationValue), glowPaint);
  }

  void _drawEnhancedSoundBar(Canvas canvas, double x, double centerY,
      double height, Paint paint, int index, int totalBars) {
    final double halfHeight = height / 2;

    // Variation de couleur pour un effet plus dynamique
    // Les barres extérieures sont plus claires, les barres centrales plus vives
    final int distanceFromCenter = (totalBars ~/ 2 - index).abs();
    final double opacity =
        0.7 + 0.3 * (1 - distanceFromCenter / (totalBars / 2));

    paint.color = Colors.white.withOpacity(opacity);

    // Dessiner la barre avec des bords arrondis
    final path = Path()
      ..moveTo(x, centerY - halfHeight)
      ..lineTo(x, centerY + halfHeight);

    canvas.drawPath(path, paint);

    // Ajouter un point lumineux aux extrémités des barres centrales
    if (index > totalBars / 4 && index < totalBars * 3 / 4) {
      final dotPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill;

      canvas.drawCircle(Offset(x, centerY - halfHeight), 2, dotPaint);
      canvas.drawCircle(Offset(x, centerY + halfHeight), 2, dotPaint);
    }
  }

  @override
  bool shouldRepaint(EnhancedSoundWavePainter oldDelegate) {
    return oldDelegate.animationValue != animationValue;
  }
}
