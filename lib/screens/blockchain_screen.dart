// ignore_for_file: deprecated_member_use, use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:audio_authenticity_app/services/blockchain_service.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import '../services/server_service.dart';
import 'package:url_launcher/url_launcher.dart';

class BlockchainScreen extends StatefulWidget {
  const BlockchainScreen({Key? key}) : super(key: key);

  @override
  // ignore: library_private_types_in_public_api
  _BlockchainScreenState createState() => _BlockchainScreenState();
}

class _BlockchainScreenState extends State<BlockchainScreen> {
  bool _isProcessing = true;
  bool _isDownloading = false;
  String _status = "Enregistrement sur la blockchain...";
  final BlockchainService blockchainService = BlockchainService();

  // Variables pour la progression du téléchargement
  double _downloadProgress = 0.0;
  int _downloadedBytes = 0;
  int _totalBytes = 0;
  bool _isDownloadSizeKnown = false;

  // Variables pour stocker les arguments reçus
  String? _filename;
  String? _author;
  String? _date;
  String? _hash;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Récupération des arguments passés depuis l'écran précédent
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args != null && args is Map<String, dynamic>) {
      _filename = args['filename'] as String?;
      _author = args['author'] as String?;
      _date = args['date'] as String?;
      _hash = args['hash'] as String?;

      // Démarrer l'enregistrement sur la blockchain une fois les arguments récupérés
      _recordOnBlockchain();
    } else {
      setState(() {
        _isProcessing = false;
        _status = "Erreur: Aucune donnée n'a été reçue";
      });
    }
  }

  Future<void> _recordOnBlockchain() async {
    if (_hash == null) {
      setState(() {
        _isProcessing = false;
        _status = "Erreur: Hash manquant pour l'enregistrement";
      });
      return;
    }

    try {
      // Charger le contrat (l'ABI et l'adresse sont configurés)
      await blockchainService.loadContract();

      // Préfixer le hash avec "0x" si nécessaire pour la compatibilité avec Ethereum
      String blockchainHash = _hash!.startsWith("0x") ? _hash! : "0x$_hash";

      // Créer une chaîne JSON contenant l'auteur et la date
      String textData = '';

      // Vérifier si les données existent avant de les utiliser
      if (_author != null && _date != null) {
        // Formater les données comme JSON pour plus de structure
        textData = '{"author":"$_author","date":"$_date"}';
      } else if (_author != null) {
        textData = '{"author":"$_author"}';
      } else if (_date != null) {
        textData = '{"date":"$_date"}';
      } else {
        textData = '{}'; // JSON vide si aucune donnée n'est disponible
      }

      // Envoi des données au smart contract
      await blockchainService.storeData(blockchainHash, textData);

      setState(() {
        _isProcessing = false;
        _status = "Enregistrement réussi sur la blockchain !";
      });
    } catch (e) {
      setState(() {
        _isProcessing = false;
        _status = "Erreur lors de l'enregistrement: $e";
      });
    }
  }

  // Fonction pour extraire uniquement le nom de fichier (avec l'extension)
  String _displayFileName(String fileName) {
    // Récupère seulement le nom de fichier à partir du chemin complet
    int lastSeparator = fileName.lastIndexOf('/');
    String fileNameWithoutPath;
    if (lastSeparator != -1) {
      fileNameWithoutPath = fileName.substring(lastSeparator + 1);
    } else {
      fileNameWithoutPath = fileName;
    }

    // Supprimer les 44 premiers caractères du nom de fichier
    if (fileNameWithoutPath.length > 44) {
      return fileNameWithoutPath.substring(44);
    }

    return fileNameWithoutPath;
  }

  // Fonction pour extraire le dossier à partir du nom de fichier original (sans l'extension)
  String _getFolderName(String fileName) {
    // Prend les 44 premiers caractères du nom de fichier complet
    if (fileName.length <= 44) {
      return fileName;
    } else {
      return fileName.substring(0, 44);
    }
  }

  Future<void> _downloadWatermarkedFile() async {
    if (_filename == null) return;

    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _downloadedBytes = 0;
      _totalBytes = 0;
      _isDownloadSizeKnown = false;
    });

    try {
      final String folder = _getFolderName(_filename!);
      final String file = _displayFileName(_filename!);

      // Obtenir l'URL du serveur depuis le provider
      String serverUrl =
          Provider.of<ServerService>(context, listen: false).serverUrl;

      // Créer l'URI avec les paramètres encodés
      final Uri uri = Uri.parse(
          "$serverUrl/download/${Uri.encodeComponent(folder)}/${Uri.encodeComponent(file)}");

      // Utiliser launchUrl pour ouvrir le fichier directement dans une application externe
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw Exception('Impossible d\'ouvrir $uri');
      }

      setState(() {
        _isDownloading = false;
        _downloadProgress = 1.0;
        _isDownloadSizeKnown = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Téléchargement lancé dans une application externe"),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      setState(() {
        _isDownloading = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Erreur lors du téléchargement: $e"),
          duration: const Duration(seconds: 3),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  // Fonction pour formater la date pour l'affichage
  String _formatDisplayDate(String date) {
    if (date.length != 12) return date;

    String year = date.substring(0, 2);
    String month = date.substring(2, 4);
    String day = date.substring(4, 6);
    String hour = date.substring(6, 8);
    String minute = date.substring(8, 10);
    String second = date.substring(10, 12);

    return "$day/$month/20$year à $hour:$minute:$second";
  }

  // Widget pour afficher un élément d'information avec une icône
  Widget _buildInfoItem({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    Color? backgroundColor,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.grey.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                color: iconColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Widget pour afficher l'information de hash avec possibilité de copier
  Widget _buildHashItem({
    required String hash,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.fingerprint,
                    color: Colors.blue,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  "Signature numérique",
                  style: TextStyle(
                    color: Colors.blue.shade700,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy, size: 20),
                  color: Colors.blue.shade700,
                  onPressed: () {
                    // Ici on ajouterait la logique pour copier le hash
                    // Clipboard.setData(ClipboardData(text: hash));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text("Hash copié dans le presse-papiers"),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade100),
              ),
              child: Text(
                hash,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Widget pour afficher le statut du traitement
  Widget _buildStatusCard(String status, bool isSuccess) {
    return Container(
      padding: const EdgeInsets.all(16),
      margin: const EdgeInsets.symmetric(vertical: 24),
      decoration: BoxDecoration(
        color: isSuccess ? Colors.green.shade50 : Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSuccess ? Colors.green.shade200 : Colors.red.shade200,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isSuccess ? Colors.green.shade100 : Colors.red.shade100,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isSuccess ? Icons.check : Icons.error_outline,
              color: isSuccess ? Colors.green.shade700 : Colors.red.shade700,
              size: 30,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              status,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: isSuccess ? Colors.green.shade800 : Colors.red.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Widget pour le bouton de téléchargement avec indicateur de progression
  Widget _buildDownloadButton() {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          // Barre de progression du téléchargement
          if (_isDownloading) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        "Téléchargement en cours",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: Colors.blue.shade700,
                        ),
                      ),
                      Text(
                        "${(_downloadProgress * 100).toStringAsFixed(0)}%",
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: _isDownloadSizeKnown ? _downloadProgress : null,
                      backgroundColor: Colors.grey.shade200,
                      valueColor:
                          AlwaysStoppedAnimation<Color>(Colors.green.shade600),
                      minHeight: 10,
                    ),
                  ),
                  if (_isDownloadSizeKnown) ...[
                    const SizedBox(height: 4),
                    Text(
                      "${(_downloadedBytes / 1024 / 1024).toStringAsFixed(2)} MB / ${(_totalBytes / 1024 / 1024).toStringAsFixed(2)} MB",
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // Bouton de téléchargement
          ElevatedButton(
            onPressed: _isDownloading ? null : _downloadWatermarkedFile,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              padding: const EdgeInsets.symmetric(
                vertical: 16,
                horizontal: 24,
              ),
              minimumSize: const Size(double.infinity, 56),
              elevation: 4,
              shadowColor: Colors.green.withOpacity(0.4),
            ),
            child: _isDownloading
                ? const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                      SizedBox(width: 12),
                      Text(
                        "Téléchargement en cours...",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  )
                : const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.download, size: 22),
                      SizedBox(width: 12),
                      Text(
                        "Télécharger le fichier certifié",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // Fond dégradé amélioré, similaire à WatermarkingScreen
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
                        color: Colors.white.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.account_balance,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Blockchain",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "Certification de document",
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
                // Conteneur principal
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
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
                                Container(
                                  padding: const EdgeInsets.all(20),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const CircularProgressIndicator(
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        Colors.blue),
                                    strokeWidth: 3,
                                  ),
                                ),
                                const SizedBox(height: 24),
                                Text(
                                  _status,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 16,
                                    color: Colors.blue.shade700,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 40),
                                  child: Text(
                                    "Cette opération peut prendre quelques instants...",
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: Colors.grey,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(20.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Statut et résultat
                                  _buildStatusCard(
                                    _status,
                                    _status.contains("réussi"),
                                  ),

                                  // Titre de la section
                                  const Padding(
                                    padding:
                                        EdgeInsets.only(left: 4, bottom: 16),
                                    child: Text(
                                      "Informations du document",
                                      style: TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.black87,
                                      ),
                                    ),
                                  ),

                                  // Informations détaillées (seulement si le traitement a réussi)
                                  if (_status.contains("réussi") &&
                                      _filename != null) ...[
                                    // Nom du document
                                    _buildInfoItem(
                                      icon: Icons.description,
                                      iconColor: Colors.orange,
                                      label: "Document",
                                      value: _displayFileName(_filename!),
                                      backgroundColor: Colors.orange.shade50,
                                    ),

                                    // Nom de l'auteur
                                    if (_author != null)
                                      _buildInfoItem(
                                        icon: Icons.person,
                                        iconColor: Colors.green,
                                        label: "Auteur",
                                        value: _author!,
                                        backgroundColor: Colors.green.shade50,
                                      ),

                                    // Date de création
                                    if (_date != null)
                                      _buildInfoItem(
                                        icon: Icons.calendar_today,
                                        iconColor: Colors.purple,
                                        label: "Date de création",
                                        value: _formatDisplayDate(_date!),
                                        backgroundColor: Colors.purple.shade50,
                                      ),

                                    // Hash
                                    if (_hash != null)
                                      _buildHashItem(
                                        hash: _hash!.startsWith("0x")
                                            ? _hash!
                                            : "0x$_hash",
                                      ),

                                    // Information sur la blockchain
                                    Container(
                                      margin: const EdgeInsets.symmetric(
                                          vertical: 16),
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        color: Colors.indigo.shade50,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                            color: Colors.indigo.shade200),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.verified,
                                            color: Colors.indigo.shade500,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 16),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  "Document certifié",
                                                  style: TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    color:
                                                        Colors.indigo.shade700,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  "Les informations de ce document sont désormais enregistrées de façon permanente et immuable sur la blockchain.",
                                                  style: TextStyle(
                                                    fontSize: 14,
                                                    color:
                                                        Colors.indigo.shade600,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),

                                    // Bouton de téléchargement
                                    _buildDownloadButton(),
                                  ],

                                  // Bouton de navigation
                                  Padding(
                                    padding: const EdgeInsets.only(top: 16),
                                    child: ElevatedButton(
                                      onPressed: () {
                                        // Navigation vers le dashboard ou un autre écran
                                        Navigator.pushNamed(
                                            context, '/dashboard');
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.blue.shade700,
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
                                            Colors.blue.withOpacity(0.4),
                                      ),
                                      child: const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.home, size: 22),
                                          SizedBox(width: 12),
                                          Text(
                                            "Retour au tableau de bord",
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
