// ignore_for_file: depend_on_referenced_packages, deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
// Importer le package crypto pour le recalcul du hash
import 'package:crypto/crypto.dart';
import '../services/server_service.dart';

class WatermarkScreen extends StatefulWidget {
  const WatermarkScreen({super.key});

  @override
  State<WatermarkScreen> createState() => _WatermarkScreenState();
}

class _WatermarkScreenState extends State<WatermarkScreen>
    with SingleTickerProviderStateMixin {
  String? name;
  String? date;
  String? formattedDate;
  String? formattedTime;
  String? hash;
  String? recalculatedHash; // Pour stocker le hash recalculé
  bool isLoading = false;
  bool isVerifyingOnBlockchain =
      false; // Pour l'état de vérification blockchain
  bool isHashValid = false; // Flag pour indiquer si le hash est valide
  bool isHashOnBlockchain =
      false; // Flag pour indiquer si le hash est sur la blockchain
  String _uploadedFilename = "";
  String blockchainVerificationResult =
      ""; // Pour stocker le résultat de la vérification

  // GlobalKey pour cibler le widget de résultat
  final GlobalKey _extractionCardKey = GlobalKey();

  // Dégradé fixe mauve et bleu
  final LinearGradient _fixedGradient = const LinearGradient(
    colors: [
      Color.fromARGB(255, 16, 36, 128), // Bleu moyen
      Color(0xFF3A0CA3), // Mauve
    ],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  late AnimationController _animationController;
  late Animation<double> _fadeInAnimation;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _fadeInAnimation = CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeInOut,
    );

    _scaleAnimation =
        Tween<double>(begin: 0.95, end: 1.0).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutBack,
    ));

    _animationController.forward();
  }

  @override
  void dispose() {
    _animationController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.isNotEmpty) {
      setState(() {
        _uploadedFilename = args;
      });
    }
  }

  // Format datetime from yyMMddHHmmss
  void _formatDateTime(String rawDate) {
    try {
      if (rawDate.length == 12) {
        String year = "20${rawDate.substring(0, 2)}";
        String month = rawDate.substring(2, 4);
        String day = rawDate.substring(4, 6);
        String hour = rawDate.substring(6, 8);
        String minute = rawDate.substring(8, 10);
        String second = rawDate.substring(10, 12);

        formattedDate = "$day/$month/$year";
        formattedTime = "$hour:$minute:$second";
      } else {
        formattedDate = rawDate;
        formattedTime = "";
      }
    } catch (e) {
      formattedDate = rawDate;
      formattedTime = "";
    }
  }

  // Fonction pour recalculer le hash à partir du nom et de la date
  String _generateDoubleHash(String author, String shortDate) {
    String input = author + shortDate;
    String sha256Hash = sha256.convert(utf8.encode(input)).toString();

    return sha256Hash;
  }

  // Vérifie si le hash extrait correspond au hash recalculé
  void _verifyHash() {
    if (name != null && date != null && hash != null) {
      recalculatedHash = _generateDoubleHash(name!, date!);
      isHashValid = hash == recalculatedHash;
    } else {
      isHashValid = false;
    }
  }

  // Fonction pour vérifier le hash sur la blockchain
  Future<void> _verifyHashOnBlockchain() async {
    if (hash == null) return;

    // Naviguer vers l'écran de vérification blockchain avec le hash comme argument
    Navigator.of(context).pushNamed(
      '/verifierB',
      arguments: hash,
    );
  }

  Future<void> extractWatermark() async {
    setState(() {
      isLoading = true;
      name = date = hash = formattedDate = formattedTime = null;
      recalculatedHash = null;
      isHashValid = false;
      isHashOnBlockchain = false;
      blockchainVerificationResult = "";
    });

    try {
      String serverUrl =
          Provider.of<ServerService>(context, listen: false).serverUrl;
      var uri = Uri.parse('$serverUrl/extract_watermark');
      final response = await http.post(
        uri,
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({"filename": _uploadedFilename}),
      );

      if (response.statusCode == 200) {
        var jsonResponse = jsonDecode(response.body);
        List<String> parts = jsonResponse['watermark'].split('|');

        String rawName = parts[0].split(':')[1].trim();
        String rawDate = parts[1].split(':')[1].trim();
        String rawHash = parts[2].split(':')[1].trim();

        _formatDateTime(rawDate);

        setState(() {
          name = rawName;
          date = rawDate;
          hash = rawHash;
        });

        // Recalculer et vérifier le hash
        _verifyHash();

        // Défilement automatique vers la carte d'extraction après la fin du rendu
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_extractionCardKey.currentContext != null) {
            Scrollable.ensureVisible(
              _extractionCardKey.currentContext!,
              duration: const Duration(milliseconds: 500),
            );
          }
        });
      } else {
        setState(() {
          name = 'Erreur: ${response.statusCode}';
        });
      }
    } catch (e) {
      setState(() {
        name = 'Erreur: $e';
      });
    }

    setState(() {
      isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final displayFilename = _uploadedFilename.length > 44
        ? _uploadedFilename.substring(44)
        : _uploadedFilename;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text(
          'Extraction Watermark',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 22,
            letterSpacing: 0.5,
            color: Colors.white,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
          // Arrière-plan à dégradé fixe
          Container(
            decoration: BoxDecoration(
              gradient: _fixedGradient,
            ),
          ),
          // Content with animations
          SafeArea(
            child: FadeTransition(
              opacity: _fadeInAnimation,
              child: ScaleTransition(
                scale: _scaleAnimation,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        children: [
                          // File icon with glassmorphism effect
                          Container(
                            height: 120,
                            width: 120,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.15),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.1),
                                  blurRadius: 20,
                                  spreadRadius: 5,
                                ),
                              ],
                              border: Border.all(
                                color: Colors.white.withOpacity(0.2),
                                width: 1.5,
                              ),
                            ),
                            child: const Center(
                              child: Icon(
                                Icons.insert_drive_file_outlined,
                                size: 65,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 40),

                          // Filename card with glassmorphism
                          _buildGlassmorphicCard(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.indigo.withOpacity(0.1),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.description_outlined,
                                        color: Colors.indigo,
                                        size: 22,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    const Text(
                                      "Fichier à analyser",
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 18,
                                        color: Colors.indigo,
                                      ),
                                    ),
                                  ],
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 12),
                                  child: Divider(
                                    color: Colors.indigo,
                                    thickness: 0.5,
                                    height: 1,
                                  ),
                                ),
                                Text(
                                  displayFilename,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.black87,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 30),

                          // Extraction button
                          SizedBox(
                            width: double.infinity,
                            height: 60,
                            child: ElevatedButton(
                              onPressed: isLoading ? null : extractWatermark,
                              style: ElevatedButton.styleFrom(
                                backgroundColor:
                                    const Color.fromARGB(255, 7, 114, 237),
                                foregroundColor:
                                    const Color.fromARGB(255, 227, 229, 240),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                elevation: 8,
                                shadowColor:
                                    const Color.fromARGB(255, 39, 104, 195)
                                        .withOpacity(0.5),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 15),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (isLoading)
                                    Container(
                                      width: 24,
                                      height: 24,
                                      margin: const EdgeInsets.only(right: 12),
                                      child: const CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2.5,
                                      ),
                                    )
                                  else
                                    Container(
                                      margin: const EdgeInsets.only(right: 12),
                                      child: const Icon(
                                        Icons.water_drop,
                                        color: Colors.white,
                                        size: 26,
                                      ),
                                    ),
                                  Text(
                                    isLoading
                                        ? 'Extraction en cours...'
                                        : 'Extraire le watermark',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          const SizedBox(height: 35),

                          // Watermark results card
                          if (name != null && date != null && hash != null)
                            AnimatedOpacity(
                              key: _extractionCardKey,
                              opacity: 1.0,
                              duration: const Duration(milliseconds: 500),
                              child: _buildGlassmorphicCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Header with icon
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF4361EE)
                                                .withOpacity(0.1),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Icon(
                                            isHashValid
                                                ? Icons.verified
                                                : Icons.warning,
                                            color: isHashValid
                                                ? const Color(0xFF4361EE)
                                                : Colors.orange,
                                            size: 22,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Text(
                                          isHashValid
                                              ? "Watermark vérifié"
                                              : "Watermark détecté",
                                          style: TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.bold,
                                            color: isHashValid
                                                ? const Color(0xFF4361EE)
                                                : Colors.orange,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const Padding(
                                      padding:
                                          EdgeInsets.symmetric(vertical: 16),
                                      child: Divider(
                                        color: Color(0xFF4361EE),
                                        thickness: 0.5,
                                        height: 1,
                                      ),
                                    ),

                                    // Information cards
                                    _buildInfoCard(
                                      icon: Icons.person_outlined,
                                      iconColor: const Color(0xFF4CC9F0),
                                      label: "Nom",
                                      value: name!,
                                    ),

                                    const SizedBox(height: 16),

                                    // Date and time cards in a row
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: _buildInfoCard(
                                            icon: Icons.calendar_today_outlined,
                                            iconColor: const Color(0xFF4895EF),
                                            label: "Date",
                                            value: formattedDate ?? date!,
                                          ),
                                        ),
                                        if (formattedTime != null &&
                                            formattedTime!.isNotEmpty)
                                          const SizedBox(width: 12),
                                        if (formattedTime != null &&
                                            formattedTime!.isNotEmpty)
                                          Expanded(
                                            child: _buildInfoCard(
                                              icon: Icons.access_time_outlined,
                                              iconColor:
                                                  const Color(0xFF560BAD),
                                              label: "Heure",
                                              value: formattedTime!,
                                            ),
                                          ),
                                      ],
                                    ),

                                    const SizedBox(height: 16),

                                    // Hash extrait avec indicateur de validité
                                    _buildInfoCard(
                                      icon: Icons.fingerprint,
                                      iconColor: const Color(0xFFF72585),
                                      label: "Hash Extrait",
                                      isHash: true,
                                      value: hash!,
                                    ),

                                    const SizedBox(height: 16),

                                    // Hash recalculé
                                    if (recalculatedHash != null)
                                      _buildInfoCard(
                                        icon: Icons.refresh,
                                        iconColor: isHashValid
                                            ? Colors.green
                                            : Colors.red,
                                        label: "Hash Recalculé",
                                        isHash: true,
                                        value: recalculatedHash!,
                                      ),

                                    const SizedBox(height: 24),

                                    // Nouveau bouton pour vérifier sur la blockchain
                                    SizedBox(
                                      width: double.infinity,
                                      height: 55,
                                      child: ElevatedButton(
                                        onPressed: isVerifyingOnBlockchain
                                            ? null
                                            : _verifyHashOnBlockchain,
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor:
                                              const Color(0xFF7209B7),
                                          foregroundColor: Colors.white,
                                          shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          ),
                                          elevation: 4,
                                          shadowColor: const Color(0xFF7209B7)
                                              .withOpacity(0.4),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            if (isVerifyingOnBlockchain)
                                              Container(
                                                width: 20,
                                                height: 20,
                                                margin: const EdgeInsets.only(
                                                    right: 12),
                                                child:
                                                    const CircularProgressIndicator(
                                                  color: Colors.white,
                                                  strokeWidth: 2.5,
                                                ),
                                              )
                                            else
                                              Container(
                                                margin: const EdgeInsets.only(
                                                    right: 12),
                                                child: const Icon(
                                                  Icons.link,
                                                  color: Colors.white,
                                                  size: 22,
                                                ),
                                              ),
                                            Text(
                                              isVerifyingOnBlockchain
                                                  ? 'Vérification en cours...'
                                                  : 'Vérifier sur la Blockchain',
                                              style: const TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),

                                    // Résultat de la vérification blockchain
                                    if (blockchainVerificationResult.isNotEmpty)
                                      Container(
                                        margin: const EdgeInsets.only(top: 20),
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(16),
                                        decoration: BoxDecoration(
                                          color: isHashOnBlockchain
                                              ? Colors.teal.shade50
                                              : Colors.amber.shade50,
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isHashOnBlockchain
                                                ? Colors.teal.shade300
                                                : Colors.amber.shade300,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: isHashOnBlockchain
                                                    ? Colors.teal.shade100
                                                    : Colors.amber.shade100,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              child: Icon(
                                                isHashOnBlockchain
                                                    ? Icons.verified_user
                                                    : Icons.help_outline,
                                                color: isHashOnBlockchain
                                                    ? Colors.teal
                                                    : Colors.amber.shade800,
                                                size: 24,
                                              ),
                                            ),
                                            const SizedBox(width: 16),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    isHashOnBlockchain
                                                        ? "Certifié sur la blockchain"
                                                        : "Non trouvé sur la blockchain",
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 17,
                                                      color: isHashOnBlockchain
                                                          ? Colors.teal.shade800
                                                          : Colors
                                                              .amber.shade800,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    blockchainVerificationResult,
                                                    style: TextStyle(
                                                      color: isHashOnBlockchain
                                                          ? Colors.teal.shade700
                                                          : Colors
                                                              .amber.shade700,
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),

                                    const SizedBox(height: 24),

                                    // Statut de validation
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: isHashValid
                                            ? Colors.green.shade50
                                            : Colors.red.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isHashValid
                                              ? Colors.green.shade300
                                              : Colors.red.shade300,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: isHashValid
                                                  ? Colors.green.shade100
                                                  : Colors.red.shade100,
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Icon(
                                              isHashValid
                                                  ? Icons.check_circle
                                                  : Icons.dangerous,
                                              color: isHashValid
                                                  ? Colors.green
                                                  : Colors.red,
                                              size: 24,
                                            ),
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  isHashValid
                                                      ? "Document authentique"
                                                      : "Document modifié",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 18,
                                                    color: isHashValid
                                                        ? Colors.green.shade800
                                                        : Colors.red.shade800,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  isHashValid
                                                      ? "Le hash correspond. L'intégrité du document est vérifiée."
                                                      : "Le hash ne correspond pas. Le document a peut-être été modifié.",
                                                  style: TextStyle(
                                                    color: isHashValid
                                                        ? Colors.green.shade700
                                                        : Colors.red.shade700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Glassmorphic card widget
  Widget _buildGlassmorphicCard({required Widget child}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withOpacity(0.9),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            blurRadius: 20,
            spreadRadius: 0,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: child,
      ),
    );
  }

  // Info card for each data point
  Widget _buildInfoCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    bool isHash = false,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.grey.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.grey.shade200,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: iconColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                "$label :",
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: iconColor,
                ),
              ),
              if (isHash) const Spacer(),
              if (isHash)
                IconButton(
                  icon: const Icon(Icons.copy_outlined, size: 20),
                  color: Colors.grey.shade600,
                  onPressed: () {
                    // Copy functionality would be implemented here
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (isHash)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: Colors.grey.shade300,
                  width: 1,
                ),
              ),
              child: SelectableText(
                value,
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: 'monospace',
                  color: Colors.grey.shade800,
                  letterSpacing: 0.5,
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey.shade800,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
