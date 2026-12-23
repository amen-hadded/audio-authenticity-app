// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
// ignore: depend_on_referenced_packages
import 'package:crypto/crypto.dart';
import '../services/server_service.dart';

class WatermarkingScreen extends StatefulWidget {
  const WatermarkingScreen({super.key});

  @override
  // ignore: library_private_types_in_public_api
  _WatermarkingScreenState createState() => _WatermarkingScreenState();
}

class _WatermarkingScreenState extends State<WatermarkingScreen> {
  bool _isProcessing = false;
  String _status = "Prêt à ajouter le watermark";
  String? _filename;
  bool _watermarkAdded = false;
  // Stockage du watermark complet pour l'envoi (104 caractères fixes)
  // ignore: unused_field
  String _watermarkText = "";
  // Stockage des éléments pour l'affichage détaillé
  String _authorDisplay = "";
  String _dateDisplay = "";
  String _hashDisplay = "";

  final TextEditingController _authorController = TextEditingController();

  // Taille totale fixe du watermark pour l'envoi
  static const int fixedLength = 104;
  // Le hash SHA256 sera toujours sur 64 caractères.
  static const int hashLength = 64;
  // Format court de la date sur 12 caractères ("yyMMddHHmmss")
  static const int shortDateLength = 12;
  // Libellés utilisés dans le texte envoyé : "A:" (2), "|D:" (3), "|H:" (3)
  static const int constantLength = 2 + 3 + 3; // 8

  // Calcul du nombre maximal de caractères pour le nom de l'auteur
  int get maxAuthorLength =>
      fixedLength - (constantLength + shortDateLength + hashLength);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args != null && args is String) {
      _filename = args;
    }
  }

  // Format court de la date en "yyMMddHHmmss"
  String _formatShortDate(DateTime date) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    String year = date.year.toString().substring(2);
    String month = twoDigits(date.month);
    String day = twoDigits(date.day);
    String hour = twoDigits(date.hour);
    String minute = twoDigits(date.minute);
    String second = twoDigits(date.second);
    return "$year$month$day$hour$minute$second";
  }

  // Calcule le hash SHA256 directement
  String _generateHash(String author, String shortDate) {
    String input = author + shortDate;
    String sha256Hash = sha256.convert(utf8.encode(input)).toString();
    return sha256Hash;
  }

  // Construit le watermark concis (104 caractères) pour l'envoi
  String _buildWatermark(String author, String shortDate, String hash) {
    String watermark = "A:$author|D:$shortDate|H:$hash";
    if (watermark.length < fixedLength) {
      watermark = watermark.padRight(fixedLength, " ");
    } else if (watermark.length > fixedLength) {
      watermark = watermark.substring(0, fixedLength);
    }
    return watermark;
  }

  // Construit l'affichage détaillé du watermark avec séparation des éléments
  Widget _buildWatermarkDisplay() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200, width: 1.5),
        boxShadow: [
          BoxShadow(
            // ignore: duplicate_ignore
            // ignore: deprecated_member_use
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Titre du watermark
          const Text(
            "Détails du watermark",
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.blue,
            ),
          ),
          const Divider(height: 24, thickness: 1),
          // Affichage de l'auteur
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.person, size: 20, color: Colors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Auteur",
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      _authorDisplay,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Affichage détaillé de la date
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child:
                    const Icon(Icons.date_range, size: 20, color: Colors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Date",
                      style: TextStyle(
                        color: Colors.blue,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    _buildFormattedDate(_dateDisplay),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Affichage du hash
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.blue.shade100,
                  borderRadius: BorderRadius.circular(8),
                ),
                child:
                    const Icon(Icons.fingerprint, size: 20, color: Colors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          "Signature numérique",
                          style: TextStyle(
                            color: Colors.blue,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green.shade100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            "SHA256",
                            style: TextStyle(
                              color: Colors.green.shade700,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _hashDisplay,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Fonction qui formate la date pour l'affichage
  Widget _buildFormattedDate(String date) {
    if (date.length != shortDateLength) {
      return Text(date, style: const TextStyle(fontWeight: FontWeight.bold));
    }
    String year = date.substring(0, 2);
    String month = date.substring(2, 4);
    String day = date.substring(4, 6);
    String hour = date.substring(6, 8);
    String minute = date.substring(8, 10);
    String second = date.substring(10, 12);

    return RichText(
      text: TextSpan(
        style: const TextStyle(
          color: Colors.black,
          fontWeight: FontWeight.bold,
          fontSize: 16,
        ),
        children: [
          TextSpan(
              text: "$day/$month/20$year ",
              style: const TextStyle(fontSize: 16)),
          const TextSpan(
              text: "à ", style: TextStyle(fontWeight: FontWeight.normal)),
          TextSpan(text: "$hour:$minute:$second"),
        ],
      ),
    );
  }

  Future<void> _applyWatermark() async {
    if (_filename == null) {
      setState(() => _status = "Nom de fichier non trouvé.");
      return;
    }

    String author = _authorController.text.trim();
    if (author.isEmpty) {
      setState(() => _status = "Veuillez renseigner le nom de l'auteur.");
      return;
    }
    if (author.length > maxAuthorLength) {
      setState(() {
        _status =
            "Nom de l'auteur trop long. Maximum autorisé : $maxAuthorLength caractères.";
      });
      return;
    }

    setState(() {
      _isProcessing = true;
      _status = "Ajout du watermark...";
    });

    try {
      DateTime now = DateTime.now();
      String shortDate = _formatShortDate(now);
      String computedHash = _generateHash(author, shortDate);

      // Mise à jour des variables pour l'affichage détaillé
      _authorDisplay = author;
      _dateDisplay = shortDate;
      _hashDisplay = computedHash;

      // Construction du watermark pour l'envoi (104 caractères)
      String watermark = _buildWatermark(author, shortDate, computedHash);

      // Envoi vers le serveur
      String serverUrl =
          Provider.of<ServerService>(context, listen: false).serverUrl;
      final url = Uri.parse("$serverUrl/watermark");
      final response = await http.post(
        url,
        headers: {"Content-Type": "application/json"},
        body: json.encode({
          "filename": _filename,
          "author": author,
          "date": shortDate,
          "hash": computedHash,
          "watermark_text": watermark,
        }),
      );

      if (response.statusCode == 200) {
        setState(() {
          _isProcessing = false;
          _status = "Watermark ajouté avec succès!";
          _watermarkAdded = true;
          _watermarkText = watermark;
        });
      } else {
        setState(() {
          _isProcessing = false;
          _status = "Erreur: ${response.body}";
        });
      }
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _status = "Exception: $e";
      });
    }
  }

  @override
  void dispose() {
    _authorController.dispose();
    super.dispose();
  }

  // Fonction pour supprimer les 44 premiers caractères du nom de fichier pour l'affichage
  String _displayFileName(String fileName) {
    if (fileName.length > 44) {
      return fileName.substring(44);
    }
    return fileName;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // Fond dégradé amélioré
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.indigo.shade800, Colors.blue.shade500],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // En-tête avec titre et icône
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        // ignore: duplicate_ignore
                        // ignore: deprecated_member_use
                        color: Colors.white.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.water_drop,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Watermark Numérique",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Protection de document",
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                // Conteneur principal scrollable
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          // ignore: duplicate_ignore
                          // ignore: deprecated_member_use
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: _isProcessing
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircularProgressIndicator(
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                      Colors.blue),
                                ),
                                const SizedBox(height: 20),
                                Text(
                                  _status,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    color: Colors.blue,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: SingleChildScrollView(
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Information sur le statut
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: _watermarkAdded
                                          ? Colors.green.shade50
                                          : Colors.blue.shade50,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: _watermarkAdded
                                            ? Colors.green.shade200
                                            : Colors.blue.shade200,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _watermarkAdded
                                              ? Icons.check_circle
                                              : Icons.info,
                                          color: _watermarkAdded
                                              ? Colors.green
                                              : Colors.blue,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            _status,
                                            style: TextStyle(
                                              color: _watermarkAdded
                                                  ? Colors.green.shade800
                                                  : Colors.blue.shade800,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  // Information sur le fichier
                                  if (_filename != null) ...[
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.description,
                                            color: Colors.grey,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  "Fichier",
                                                  style: TextStyle(
                                                    color: Colors.grey,
                                                    fontSize: 12,
                                                  ),
                                                ),
                                                Text(
                                                  _displayFileName(_filename!),
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                  ],
                                  // Champ pour le nom de l'auteur
                                  const Text(
                                    "Informations d'auteur",
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextFormField(
                                    controller: _authorController,
                                    maxLength: maxAuthorLength,
                                    enabled: !_watermarkAdded,
                                    decoration: InputDecoration(
                                      labelText: "Nom de l'auteur",
                                      hintText: "Entrez votre nom complet",
                                      prefixIcon: Icon(
                                        Icons.person,
                                        color: _watermarkAdded
                                            ? Colors.grey
                                            : Colors.blue,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: Colors.blue.shade700,
                                          width: 2,
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: Colors.blue.shade200,
                                        ),
                                      ),
                                      disabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        borderSide: BorderSide(
                                          color: Colors.grey.shade300,
                                        ),
                                      ),
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 16,
                                      ),
                                      helperText:
                                          "Maximum ${maxAuthorLength.toString()} caractères",
                                      filled: true,
                                      fillColor: _watermarkAdded
                                          ? Colors.grey.shade100
                                          : Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  // Bouton pour appliquer le watermark
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 300),
                                    height: 56,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      boxShadow: _watermarkAdded
                                          ? []
                                          : [
                                              BoxShadow(
                                                color: Colors.blue.shade700
                                                    .withOpacity(0.3),
                                                blurRadius: 8,
                                                offset: const Offset(0, 4),
                                              ),
                                            ],
                                    ),
                                    child: ElevatedButton(
                                      onPressed: _watermarkAdded
                                          ? null
                                          : _applyWatermark,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: _watermarkAdded
                                            ? Colors.grey.shade300
                                            : Colors.blue.shade700,
                                        foregroundColor: Colors.white,
                                        disabledBackgroundColor:
                                            Colors.grey.shade300,
                                        disabledForegroundColor:
                                            Colors.grey.shade700,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            _watermarkAdded
                                                ? Icons.check
                                                : Icons.water_drop,
                                          ),
                                          const SizedBox(width: 12),
                                          Text(
                                            _watermarkAdded
                                                ? "Watermark appliqué"
                                                : "Appliquer le watermark",
                                            style: const TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Affichage du watermark si ajouté
                                  if (_watermarkAdded) ...[
                                    const SizedBox(height: 30),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 12,
                                        horizontal: 16,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.green.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: Colors.green.shade300,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: Colors.green.shade100,
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.verified,
                                              color: Colors.green.shade700,
                                              size: 22,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          const Text(
                                            "Document sécurisé",
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Colors.green,
                                              fontSize: 16,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    _buildWatermarkDisplay(),
                                    const SizedBox(height: 30),
                                    // Dans la classe _WatermarkingScreenState
// Modifiez le bouton "Continuer vers la blockchain" dans la méthode build() :

                                    ElevatedButton(
                                      onPressed: () => Navigator.pushNamed(
                                        context,
                                        '/blockchain',
                                        arguments: {
                                          'filename': _filename,
                                          'author': _authorDisplay,
                                          'date': _dateDisplay,
                                          'hash': _hashDisplay,
                                        },
                                      ),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.green.shade600,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 16,
                                          horizontal: 24,
                                        ),
                                        minimumSize:
                                            const Size(double.infinity, 56),
                                        elevation: 4,
                                        shadowColor:
                                            Colors.green.withOpacity(0.4),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.account_balance,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                          const SizedBox(width: 12),
                                          const Text(
                                            "Continuer vers la blockchain",
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
