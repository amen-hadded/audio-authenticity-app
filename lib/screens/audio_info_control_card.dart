// ignore_for_file: deprecated_member_use

import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:async';

class AudioVisualizerData {
  final List<double> frequencyBands; // Pour les fréquences
  final List<double> waveformData; // Pour la forme d'onde
  final double rms; // Valeur RMS (amplitude moyenne)
  final double peak; // Amplitude maximale
  final double spectralCentroid; // Centre spectral

  AudioVisualizerData({
    required this.frequencyBands,
    required this.waveformData,
    required this.rms,
    required this.peak,
    required this.spectralCentroid,
  });

  // Méthode pour simuler les données audio en temps réel
  static AudioVisualizerData simulate(double time, bool isPlaying) {
    final random = math.Random();
    final bandCount = 32; // 32 bandes de fréquence
    final waveformPoints = 100; // 100 points pour la forme d'onde

    // Génère des bandes de fréquence dynamiques avec simulation de spectre audio
    List<double> bands = List.generate(bandCount, (i) {
      if (!isPlaying) return 0.1;

      // Simule une distribution de fréquence réaliste avec plus d'énergie dans les basses et moyennes
      double baseAmplitude =
          math.sin(time * (2 + i * 0.1) + i * 0.2).abs() * 0.7;
      double randomness = random.nextDouble() * 0.3;

      // Applique une courbe non linéaire pour ressembler à un vrai signal audio
      double value = baseAmplitude + randomness;

      // Réduit progressivement l'amplitude pour les hautes fréquences
      if (i > bandCount * 0.7) {
        value *= (1 - ((i - (bandCount * 0.7)) / (bandCount * 0.3)) * 0.8);
      }

      return value *
          (1.0 - (i / bandCount) * 0.3); // Diminue légèrement avec la fréquence
    });

    // Génère la forme d'onde temporelle
    List<double> waveform = List.generate(waveformPoints, (i) {
      if (!isPlaying) return 0.5;

      // Simule une forme d'onde complexe
      double t = time + (i / waveformPoints) * 0.5;
      double sample = 0.5;

      // Ajoute plusieurs sinusoïdes à des fréquences différentes
      sample += 0.2 * math.sin(t * 10);
      sample += 0.1 * math.sin(t * 20);
      sample += 0.05 * math.sin(t * 30);
      sample += random.nextDouble() * 0.1; // Bruit

      return sample.clamp(0.0, 1.0);
    });

    // Calcule des métriques audio simulées
    double rms = isPlaying
        ? 0.4 + 0.2 * math.sin(time * 2).abs() + random.nextDouble() * 0.1
        : 0.1;
    double peak = isPlaying ? 0.7 + 0.3 * math.sin(time * 3).abs() : 0.1;
    double spectralCentroid = isPlaying ? 0.4 + 0.1 * math.cos(time) : 0.3;

    return AudioVisualizerData(
      frequencyBands: bands,
      waveformData: waveform,
      rms: rms,
      peak: peak,
      spectralCentroid: spectralCentroid,
    );
  }
}

class AudioInfoControlCard extends StatefulWidget {
  final PlatformFile? file;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final VoidCallback onTogglePlay;
  final ValueChanged<double> onSliderChanged;
  final AnimationController animationController;

  const AudioInfoControlCard({
    Key? key,
    required this.file,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.onTogglePlay,
    required this.onSliderChanged,
    required this.animationController,
  }) : super(key: key);

  @override
  State<AudioInfoControlCard> createState() => _AudioInfoControlCardState();
}

class _AudioInfoControlCardState extends State<AudioInfoControlCard>
    with SingleTickerProviderStateMixin {
  AudioVisualizerData _visualizerData = AudioVisualizerData(
    frequencyBands: List.filled(32, 0.1),
    waveformData: List.filled(100, 0.5),
    rms: 0.1,
    peak: 0.1,
    spectralCentroid: 0.3,
  );

  late Timer _visualizerTimer;
  VisualizerMode _visualizerMode = VisualizerMode.spectrum;

  @override
  void initState() {
    super.initState();

    // Met à jour les données du visualiseur 30 fois par seconde
    _visualizerTimer =
        Timer.periodic(const Duration(milliseconds: 33), (timer) {
      if (mounted) {
        setState(() {
          _visualizerData = AudioVisualizerData.simulate(
            widget.animationController.value *
                10, // Multiplie pour accélérer l'animation
            widget.isPlaying,
          );
        });
      }
    });
  }

  @override
  void dispose() {
    _visualizerTimer.cancel();
    super.dispose();
  }

  String _formatBytes(int bytes, [int decimals = 2]) {
    if (bytes == 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB", "TB"];
    final i = (math.log(bytes) / math.log(1024)).floor();
    return '${(bytes / math.pow(1024, i)).toStringAsFixed(decimals)} ${suffixes[i]}';
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, size: 20, color: Colors.white),
        ),
        const SizedBox(width: 16),
        Text("$label:",
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Colors.white.withOpacity(0.75),
            )),
        const SizedBox(width: 8),
        Expanded(
          child: Text(value,
              style: const TextStyle(
                fontSize: 15,
                color: Colors.white,
                fontWeight: FontWeight.w500,
              ),
              textAlign: TextAlign.right),
        ),
      ],
    );
  }

  Widget _buildAudioInfoCard(BuildContext context) {
    if (widget.file == null) return const SizedBox();
    return Container(
      width: MediaQuery.of(context).size.width * 0.9,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 30,
            spreadRadius: 1,
          )
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.audiotrack_rounded,
                          size: 32, color: Colors.white),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text("Fichier Audio",
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              )),
                          const SizedBox(height: 4),
                          Text(widget.file!.name,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.white.withOpacity(0.8),
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _buildDetailRow(Icons.insert_drive_file_outlined, "Taille",
                    _formatBytes(widget.file!.size)),
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.extension_outlined,
                  "Format",
                  widget.file!.extension?.toUpperCase() ?? "N/A",
                ),
                const SizedBox(height: 12),
                _buildAudioStats(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioStats() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Text(
          "Statistiques Audio",
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _buildStatItem(
                "RMS",
                "${(_visualizerData.rms * 100).toStringAsFixed(1)}%",
                _visualizerData.rms),
            const SizedBox(width: 12),
            _buildStatItem(
                "Peak",
                "${(_visualizerData.peak * 100).toStringAsFixed(1)}%",
                _visualizerData.peak),
            const SizedBox(width: 12),
            _buildStatItem(
                "Centroid",
                "${(_visualizerData.spectralCentroid * 100).toStringAsFixed(1)}%",
                _visualizerData.spectralCentroid),
          ],
        ),
      ],
    );
  }

  Widget _buildStatItem(String label, String value, double fillLevel) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Colors.white.withOpacity(0.8),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 6),
            _buildProgressBar(fillLevel),
          ],
        ),
      ),
    );
  }

  Widget _buildProgressBar(double value) {
    return Container(
      height: 4,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.2),
        borderRadius: BorderRadius.circular(2),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: value.clamp(0.0, 1.0),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                Colors.greenAccent.shade400,
                Colors.greenAccent.shade700,
              ],
            ),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioVisualizer() {
    return Column(
      children: [
        Container(
          height: 160,
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: _visualizerMode == VisualizerMode.spectrum
              ? _buildSpectrumVisualizer()
              : _buildWaveformVisualizer(),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildVisualizerToggle(VisualizerMode.spectrum, Icons.bar_chart),
            const SizedBox(width: 24),
            _buildVisualizerToggle(VisualizerMode.waveform, Icons.timeline),
          ],
        ),
      ],
    );
  }

  Widget _buildVisualizerToggle(VisualizerMode mode, IconData icon) {
    final isSelected = _visualizerMode == mode;
    return GestureDetector(
      onTap: () {
        setState(() {
          _visualizerMode = mode;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? Colors.white.withOpacity(0.25)
              : Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: isSelected ? Colors.white : Colors.white.withOpacity(0.7),
            ),
            const SizedBox(width: 8),
            Text(
              mode == VisualizerMode.spectrum ? "Spectre" : "Forme d'onde",
              style: TextStyle(
                fontSize: 14,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                color:
                    isSelected ? Colors.white : Colors.white.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSpectrumVisualizer() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final barCount = _visualizerData.frequencyBands.length;
        final barWidth = width / barCount - 2; // Espacement de 2px

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(
            barCount,
            (index) {
              final double barValue = _visualizerData.frequencyBands[index];
              final double barHeight = barValue * height * 0.95;

              // Calcule la couleur en fonction de la fréquence (bleu pour les basses, vert pour les médiums, rouge pour les aigus)
              final hue = 200.0 - (index / barCount * 160);
              final saturation = 0.8 + (barValue * 0.2);
              final lightness = 0.5 + (barValue * 0.1);

              return Container(
                width: barWidth,
                height: barHeight.clamp(3.0, height),
                decoration: BoxDecoration(
                  color: HSLColor.fromAHSL(1.0, hue, saturation, lightness)
                      .toColor(),
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(3)),
                  boxShadow: [
                    BoxShadow(
                      color: HSLColor.fromAHSL(
                              0.6, hue, saturation, lightness + 0.1)
                          .toColor(),
                      blurRadius: 8,
                      spreadRadius: 0.5,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildWaveformVisualizer() {
    return LayoutBuilder(
      builder: (context, constraints) {
        return CustomPaint(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          painter: WaveformPainter(
            waveformData: _visualizerData.waveformData,
            isPlaying: widget.isPlaying,
          ),
        );
      },
    );
  }

  Widget _buildAudioControlCard(BuildContext context) {
    return Container(
      width: MediaQuery.of(context).size.width * 0.9,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.blueGrey.withOpacity(0.2),
            Colors.blueGrey.withOpacity(0.1),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.2), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        children: [
          _buildAudioVisualizer(),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withOpacity(0.3),
                      Colors.white.withOpacity(0.1),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: IconButton(
                  icon: Icon(
                    widget.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 36,
                  ),
                  color: Colors.white,
                  onPressed: widget.onTogglePlay,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.position.toString().split('.').first,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.8),
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                widget.duration.toString().split('.').first,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.8),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 4,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white.withOpacity(0.3),
              thumbColor: Colors.white,
              overlayColor: Colors.white.withOpacity(0.3),
            ),
            child: Slider(
              min: 0,
              max: widget.duration.inSeconds.toDouble() > 0
                  ? widget.duration.inSeconds.toDouble()
                  : 1,
              value: widget.position.inSeconds
                  .toDouble()
                  .clamp(0, widget.duration.inSeconds.toDouble()),
              onChanged: widget.onSliderChanged,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildAudioInfoCard(context),
        const SizedBox(height: 24),
        _buildAudioControlCard(context),
      ],
    );
  }
}

enum VisualizerMode {
  spectrum,
  waveform,
}

class WaveformPainter extends CustomPainter {
  final List<double> waveformData;
  final bool isPlaying;

  WaveformPainter({
    required this.waveformData,
    required this.isPlaying,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    // Le dégradé pour la zone sous la ligne
    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Colors.cyanAccent.withOpacity(0.6),
        Colors.cyan.withOpacity(0.1),
      ],
    );

    final fillPaint = Paint()
      ..shader =
          gradient.createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final path = Path();
    final fillPath = Path();

    final count = waveformData.length;
    final dx = size.width / (count - 1);
    final mid = size.height / 2;
    final amplitude = isPlaying ? size.height * 0.4 : size.height * 0.1;

    // Commence au point le plus à gauche
    path.moveTo(0, mid - (waveformData[0] - 0.5) * amplitude);
    fillPath.moveTo(0, size.height);
    fillPath.lineTo(0, mid - (waveformData[0] - 0.5) * amplitude);

    // Dessine le chemin point par point avec une courbe quadratique
    for (int i = 0; i < count - 1; i++) {
      final x1 = i * dx;
      final y1 = mid - (waveformData[i] - 0.5) * amplitude;
      final x2 = (i + 1) * dx;
      final y2 = mid - (waveformData[i + 1] - 0.5) * amplitude;

      final mx = (x1 + x2) / 2;
      final my = (y1 + y2) / 2;

      // Utilise des courbes quadratiques pour un rendu plus lisse
      if (i == 0) {
        path.lineTo(x2, y2);
        fillPath.lineTo(x2, y2);
      } else {
        path.quadraticBezierTo(x1, y1, mx, my);
        fillPath.quadraticBezierTo(x1, y1, mx, my);
      }
    }

    // Complète le chemin de remplissage
    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    // Dessine d'abord le remplissage puis le contour
    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, paint);

    // Ajoute des points aux extrema pour plus d'effet visuel
    final pointPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    for (int i = 1; i < count - 1; i++) {
      final curr = waveformData[i];
      final prev = waveformData[i - 1];
      final next = waveformData[i + 1];

      // Si c'est un maximum ou minimum local, dessine un point
      if ((curr > prev && curr > next) || (curr < prev && curr < next)) {
        final x = i * dx;
        final y = mid - (curr - 0.5) * amplitude;
        canvas.drawCircle(Offset(x, y), 2, pointPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant WaveformPainter oldDelegate) {
    return oldDelegate.waveformData != waveformData ||
        oldDelegate.isPlaying != isPlaying;
  }
}
