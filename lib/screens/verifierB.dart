// ignore_for_file: unused_local_variable, file_names, deprecated_member_use

import 'package:flutter/material.dart';
import 'package:audio_authenticity_app/services/blockchain_service.dart';
import 'dart:async';
import 'dart:convert';

class BlockchainHashVerificationScreen extends StatefulWidget {
  // Le hash peut être null car il sera récupéré des arguments
  final String? hash;

  const BlockchainHashVerificationScreen({
    Key? key,
    this.hash,
  }) : super(key: key);

  @override
  // ignore: library_private_types_in_public_api
  _BlockchainHashVerificationScreenState createState() =>
      _BlockchainHashVerificationScreenState();
}

class _BlockchainHashVerificationScreenState
    extends State<BlockchainHashVerificationScreen> {
  bool _isLoading = true;
  String _status = "Vérification du hash sur la blockchain...";
  Map<String, dynamic>? _hashData;
  bool _hashFound = false;
  late final BlockchainService blockchainService;

  // Stocker le hash actuel pour y accéder facilement dans tout l'état
  late String _currentHash;

  // Completer pour permettre l'annulation propre des opérations
  Completer<void>? _operationCompleter;

  // Définir les couleurs du thème pour une apparence cohérente
  final Color _primaryColor = const Color(0xFF0A2240); // Bleu foncé
  final Color _primaryColor2 =
      const Color(0xFF2563EB); // Bleu professionnel (pour dégradé)
  final Color _cardColor = Colors.white;
  final Color _successColor = const Color(0xFF10B981); // Vert émeraude
  final Color _textColor = const Color(0xFF1F2937); // Gris très foncé
  final Color _secondaryTextColor = const Color(0xFF6B7280); // Gris moyen

  @override
  void initState() {
    super.initState();
    // Création du service blockchain
    blockchainService = BlockchainService();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // Récupérer le hash des arguments de route si disponible
    final args = ModalRoute.of(context)?.settings.arguments;

    // Initialiser le hash en fonction de la source disponible
    if (widget.hash != null) {
      _currentHash = widget.hash!;
    } else if (args is String) {
      _currentHash = args;
    } else if (args is Map && args.containsKey('hash')) {
      _currentHash = args['hash'].toString();
    } else {
      // Fallback pour gérer le cas où aucun hash n'est fourni
      _currentHash = '';
      setState(() {
        _isLoading = false;
        _status = "Erreur: Aucun hash fourni";
      });
      return;
    }

    // Nettoyer le hash si nécessaire (enlever "0x" au début si présent)
    _currentHash = _currentHash.trim();

    // Vérifier que nous avons un hash valide
    if (_currentHash.isEmpty) {
      setState(() {
        _isLoading = false;
        _status = "Erreur: Hash invalide";
      });
      return;
    }

    // Démarrer la vérification une fois que les dépendances sont disponibles
    _scheduleInitialization();
  }

  void _scheduleInitialization() {
    // Utiliser un délai très court pour permettre à l'UI de se construire complètement
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) {
        _safelyVerifyHash();
      }
    });
  }

  @override
  void dispose() {
    // Annuler toute opération en cours
    _cancelOperation();
    super.dispose();
  }

  void _cancelOperation() {
    if (_operationCompleter != null && !_operationCompleter!.isCompleted) {
      _operationCompleter!.completeError('Operation cancelled');
    }
    _operationCompleter = null;
  }

  // Méthode sécurisée pour vérifier le hash sans bloquer le débogage
  Future<void> _safelyVerifyHash() async {
    // Annuler toute opération précédente
    _cancelOperation();

    // Créer un nouveau completer
    _operationCompleter = Completer<void>();

    if (mounted) {
      setState(() {
        _isLoading = true;
        _status = "Vérification du hash $_currentHash sur la blockchain...";
      });
    }

    // Lancer une opération non-bloquante
    _nonBlockingVerifyHash().then((_) {
      if (_operationCompleter != null && !_operationCompleter!.isCompleted) {
        _operationCompleter!.complete();
      }
    }).catchError((error) {
      if (mounted &&
          _operationCompleter != null &&
          !_operationCompleter!.isCompleted) {
        _operationCompleter!.completeError(error);
        setState(() {
          _isLoading = false;
          _status = "Erreur: $error";
        });
      }
    });

    // Configurer un timeout
    Future.delayed(const Duration(seconds: 20), () {
      if (_operationCompleter != null && !_operationCompleter!.isCompleted) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _status = "Délai d'attente dépassé. Veuillez réessayer.";
          });
        }
        _operationCompleter!.completeError('Timeout');
      }
    });
  }

  // Méthode qui effectue réellement le travail, isolée pour ne pas bloquer
  Future<void> _nonBlockingVerifyHash() async {
    try {
      // Essayer de charger le contrat (avec protection contre le blocage)
      await _loadContractWithRetry();

      // Si nous sommes toujours montés et l'opération n'a pas été annulée
      if (!mounted ||
          _operationCompleter == null ||
          _operationCompleter!.isCompleted) {
        return;
      }

      // Récupérer toutes les données
      final allData = await _getUserDataWithRetry();

      // Si démontés entre-temps, ne rien faire
      if (!mounted ||
          _operationCompleter == null ||
          _operationCompleter!.isCompleted) {
        return;
      }

      if (allData.isEmpty) {
        setState(() {
          _hashData = null;
          _hashFound = false;
          _isLoading = false;
          _status = "Aucune donnée trouvée sur la blockchain";
        });
        return;
      }

      // Chercher le hash spécifique dans les données
      final foundData = _findHashInData(allData, _currentHash);

      // Mettre à jour l'état si nous sommes toujours montés
      if (mounted) {
        setState(() {
          if (foundData != null) {
            _hashData = foundData;
            _hashFound = true;
            _status = "Hash vérifié et trouvé sur la blockchain";
          } else {
            _hashData = null;
            _hashFound = false;
            _status = "Hash non trouvé sur la blockchain";
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      // Ne pas bloquer en cas d'erreur
      if (mounted) {
        setState(() {
          _isLoading = false;
          _status = "Erreur lors de la vérification: $e";
        });
      }
      rethrow; // Propager l'erreur pour la gestion dans _safelyVerifyHash
    }
  }

  // Méthode pour trouver un hash spécifique dans les données et parser le format JSON
  Map<String, dynamic>? _findHashInData(
      List<dynamic> rawData, String targetHash) {
    try {
      for (var record in rawData) {
        String hash = '';

        try {
          hash = record[0]?.toString() ?? '';

          // Nettoyer les hash pour la comparaison (enlever 0x si présent)
          String cleanedHash = hash.toLowerCase().replaceAll(' ', '');
          String cleanedTarget = targetHash.toLowerCase().replaceAll(' ', '');

          // Si les hash commencent par 0x, les enlever pour la comparaison
          if (cleanedHash.startsWith('0x')) {
            cleanedHash = cleanedHash.substring(2);
          }
          if (cleanedTarget.startsWith('0x')) {
            cleanedTarget = cleanedTarget.substring(2);
          }

          // Si le hash correspond, formater et retourner les données
          if (cleanedHash == cleanedTarget) {
            String jsonText = record[1]?.toString() ?? '';
            String owner = record[2]?.toString() ?? '';
            DateTime timestamp;

            // Conversion du timestamp avec gestion des erreurs
            if (record[3] is BigInt) {
              timestamp = DateTime.fromMillisecondsSinceEpoch(
                  (record[3] as BigInt).toInt() * 1000);
            } else if (record[3] is int) {
              timestamp = DateTime.fromMillisecondsSinceEpoch(record[3] * 1000);
            } else {
              timestamp = DateTime.now(); // Valeur par défaut
            }

            // Analyser le JSON contenu dans le texte
            Map<String, dynamic> parsedJson = {};
            try {
              parsedJson = jsonDecode(jsonText);
            } catch (e) {
              parsedJson = {
                'error': 'Format JSON invalide',
                'rawText': jsonText
              };
            }

            // Extraire les composants de date et heure séparément depuis le format personnalisé
            Map<String, String> dateTimeParts =
                _parseCustomDateFormatDetailed(parsedJson['date'] ?? '');

            // Construire la réponse avec le format spécifique demandé
            return {
              'hash': hash,
              'rawText': jsonText,
              'parsedData': parsedJson,
              'author': parsedJson['author'] ?? 'Non spécifié',
              'formattedDate': _parseCustomDateFormat(parsedJson['date'] ?? ''),
              'dateComponents': dateTimeParts,
              'owner': owner,
              'timestamp': timestamp,
            };
          }
        } catch (e) {
          // Continuer avec l'enregistrement suivant en cas d'erreur
          continue;
        }
      }
    } catch (e) {
      // En cas d'erreur générale dans la recherche
      return null;
    }

    // Hash non trouvé
    return null;
  }

  // Méthode pour parser le format de date spécial "250309190923"
  String _parseCustomDateFormat(String dateStr) {
    try {
      if (dateStr.length != 12) return "Format date invalide";

      // Format: YYMMDDHHMMSS
      // 250309190923 = 25/03/09 19:09:23
      String year = '20${dateStr.substring(0, 2)}';
      String month = dateStr.substring(2, 4);
      String day = dateStr.substring(4, 6);
      String hour = dateStr.substring(6, 8);
      String minute = dateStr.substring(8, 10);
      String second = dateStr.substring(10, 12);

      return "$day/$month/$year à $hour:$minute";
    } catch (e) {
      return "Format date invalide";
    }
  }

  // Méthode pour parser le format de date spécial "250309190923" en composants séparés
  Map<String, String> _parseCustomDateFormatDetailed(String dateStr) {
    try {
      if (dateStr.length != 12) {
        return {
          'date': 'Format invalide',
          'time': 'Format invalide',
          'year': '',
          'month': '',
          'day': '',
          'hour': '',
          'minute': '',
          'second': '',
        };
      }

      // Format: YYMMDDHHMMSS
      String year = '20${dateStr.substring(0, 2)}';
      String month = dateStr.substring(2, 4);
      String day = dateStr.substring(4, 6);
      String hour = dateStr.substring(6, 8);
      String minute = dateStr.substring(8, 10);
      String second = dateStr.substring(10, 12);

      // Obtenir le nom du mois
      List<String> months = [
        'Janvier',
        'Février',
        'Mars',
        'Avril',
        'Mai',
        'Juin',
        'Juillet',
        'Août',
        'Septembre',
        'Octobre',
        'Novembre',
        'Décembre'
      ];
      String monthName = months[int.parse(month) - 1];

      return {
        'date': "$day $monthName $year",
        'time': "$hour:$minute:$second",
        'year': year,
        'month': month,
        'monthName': monthName,
        'day': day,
        'hour': hour,
        'minute': minute,
        'second': second,
      };
    } catch (e) {
      return {
        'date': 'Format invalide',
        'time': 'Format invalide',
        'year': '',
        'month': '',
        'day': '',
        'hour': '',
        'minute': '',
        'second': '',
      };
    }
  }

  // Méthode avec retry pour charger le contrat
  Future<void> _loadContractWithRetry() async {
    int attempts = 0;
    const maxAttempts = 3;

    while (attempts < maxAttempts) {
      try {
        // Essayer de charger le contrat avec un timeout
        return await blockchainService.loadContract().timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            throw 'Timeout lors du chargement du contrat';
          },
        );
      } catch (e) {
        attempts++;
        if (attempts >= maxAttempts) rethrow;

        // Mettre à jour le statut pour montrer la tentative
        if (mounted) {
          setState(() {
            _status = "Nouvelle tentative ($attempts/$maxAttempts)...";
          });
        }

        // Attendre un peu avant de réessayer (délai exponentiel)
        await Future.delayed(Duration(milliseconds: 300 * attempts));
      }
    }
  }

  // Méthode avec retry pour récupérer les données utilisateur
  Future<List<dynamic>> _getUserDataWithRetry() async {
    int attempts = 0;
    const maxAttempts = 3;

    while (attempts < maxAttempts) {
      try {
        // Essayer de récupérer les données avec un timeout
        return await blockchainService.getUserData().timeout(
          const Duration(seconds: 60),
          onTimeout: () {
            throw 'Timeout lors de la récupération des données';
          },
        );
      } catch (e) {
        attempts++;
        if (attempts >= maxAttempts) rethrow;

        // Mettre à jour le statut pour montrer la tentative
        if (mounted) {
          setState(() {
            _status =
                "Récupération des données: tentative $attempts/$maxAttempts...";
          });
        }

        // Attendre un peu avant de réessayer (délai exponentiel)
        await Future.delayed(Duration(milliseconds: 300 * attempts));
      }
    }

    // Ce point ne devrait jamais être atteint, mais nécessaire pour le compilateur
    return [];
  }

  // Méthode pour rafraîchir les données
  Future<void> _refreshVerification() async {
    await _safelyVerifyHash();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // backgroundColor: Colors.transparent, // Ajouté pour la transparence totale
      extendBodyBehindAppBar:
          true, // Pour que l'AppBar ait le même fond que le body
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors
            .transparent, // AppBar transparent pour laisser passer le dégradé
        flexibleSpace: null,
        title: const Text(
          "Vérification de Hash",
          style: TextStyle(
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: Colors.white, // Texte blanc
          ),
        ),
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back,
              color: Colors.white), // Flèche blanche
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          // Bouton d'annulation visible pendant le chargement
          if (_isLoading)
            IconButton(
              icon: const Icon(Icons.cancel, color: Colors.white),
              onPressed: () {
                _cancelOperation();
                setState(() {
                  _isLoading = false;
                  _status = "Opération annulée";
                });
              },
              tooltip: "Annuler l'opération",
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [_primaryColor, _primaryColor2],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: RefreshIndicator(
          color: _primaryColor2,
          onRefresh: _refreshVerification,
          child: SafeArea(
            child: _isLoading ? _buildLoadingView() : _buildContent(),
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(_primaryColor),
            strokeWidth: 4.0,
          ),
          const SizedBox(height: 24),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 40),
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  _status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 16,
                    color: _textColor,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton(
                  onPressed: () {
                    _cancelOperation();
                    setState(() {
                      _isLoading = false;
                      _status = "Opération annulée";
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primaryColor,
                    side: BorderSide(color: _primaryColor),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    "Annuler",
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContent() {
    if (_hashFound && _hashData != null) {
      // Afficher les données du hash trouvé
      final data = _hashData!;

      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusCard(),
            const SizedBox(height: 20),
            // _buildSectionHeader("Détails du document"), // <-- supprimé, déplacé dans la carte
            // const SizedBox(height: 16), // <-- supprimé
            _buildMainCard(data),
            const SizedBox(height: 24),
            Center(
              child: _buildRefreshButton(),
            ),
          ],
        ),
      );
    } else {
      // Afficher message de hash non trouvé
      return _buildNotFoundContent();
    }
  }

  Widget _buildStatusCard() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: _hashFound ? _successColor : Colors.orange,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color:
                (_hashFound ? _successColor : Colors.orange).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Row(
          children: [
            Icon(
              _hashFound ? Icons.verified : Icons.warning_rounded,
              color: Colors.white,
              size: 32,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                _status,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainCard(Map<String, dynamic> data) {
    return Container(
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Ajout du titre dans la carte blanche
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0, left: 4.0),
              child: Text(
                "Détails du document",
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  color: _textColor,
                ),
              ),
            ),
            _buildHashSection(data['hash']),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: Divider(),
            ),
            _buildAuthorSection(data['author']),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: Divider(),
            ),
            _buildDateTimeSection(data['dateComponents']),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16.0),
              child: Divider(),
            ),
            _buildOwnerSection(data['owner']),
          ],
        ),
      ),
    );
  }

  Widget _buildHashSection(String hash) {
    return _buildInfoSection(
      icon: Icons.fingerprint,
      iconColor: const Color(0xFF6366F1), // Indigo
      title: "Hash du document",
      content: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: SelectableText(
          hash,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 14,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildAuthorSection(String author) {
    return _buildInfoSection(
      icon: Icons.person,
      iconColor: const Color(0xFF8B5CF6), // Violet
      title: "Auteur",
      content: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFF5F3FF), // Fond violet très clair
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFDDD6FE)),
        ),
        child: Text(
          author,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildDateTimeSection(Map<String, String> dateComponents) {
    final dayInt = int.tryParse(dateComponents['day'] ?? '0') ?? 0;
    final month = dateComponents['monthName'] ?? '';
    final year = dateComponents['year'] ?? '';
    final time = dateComponents['time'] ?? '';

    return _buildInfoSection(
      icon: Icons.calendar_today,
      iconColor: const Color(0xFF0EA5E9), // Bleu ciel
      title: "Date et heure d'enregistrement",
      content: Row(
        children: [
          Expanded(
            child: _buildDateCard(dayInt, month, year),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildTimeCard(time),
          ),
        ],
      ),
    );
  }

  Widget _buildDateCard(int day, String month, String year) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5), // Vert très clair
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFD1FAE5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const Icon(
            Icons.event,
            size: 22,
            color: Color(0xFF059669),
          ),
          const SizedBox(height: 12),
          Text(
            day.toString(),
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Color(0xFF047857),
            ),
          ),
          Text(
            month,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: Color(0xFF059669),
            ),
          ),
          Text(
            year,
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF059669),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeCard(String time) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF), // Bleu très clair
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.access_time,
            size: 22,
            color: Color(0xFF3B82F6),
          ),
          const SizedBox(height: 12),
          Text(
            time,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1D4ED8),
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            "Heure d'enregistrement",
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Color(0xFF3B82F6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOwnerSection(String owner) {
    return _buildInfoSection(
      icon: Icons.account_balance_wallet,
      iconColor: const Color(0xFFEC4899), // Rose
      title: "Propriétaire",
      content: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFFDF2F8), // Rose très clair
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFFBCFE8)),
        ),
        child: Row(
          children: [
            const Icon(Icons.security, size: 18, color: Color(0xFFDB2777)),
            const SizedBox(width: 10),
            Expanded(
              child: SelectableText(
                _truncateAddress(owner),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 14,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Widget pour construire une section d'information standard avec icône
  Widget _buildInfoSection({
    required IconData icon,
    required Color iconColor,
    required String title,
    required Widget content,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: iconColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 12),
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: _secondaryTextColor,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        content,
      ],
    );
  }

  Widget _buildRefreshButton() {
    return ElevatedButton.icon(
      icon: const Icon(Icons.refresh, size: 18),
      label: const Text("Revérifier le document"),
      style: ElevatedButton.styleFrom(
        backgroundColor: _primaryColor,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        elevation: 2,
      ),
      onPressed: _refreshVerification,
    );
  }

  Widget _buildNotFoundContent() {
    return Center(
        child: SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2), // Rouge très clair
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Icon(
                Icons.search_off,
                size: 64,
                color: Color(0xFFDC2626), // Rouge
              ),
            ),
            const SizedBox(height: 24),
            Text(
              _hashFound ? "Document trouvé" : "Document non trouvé",
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: _textColor,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  const Text(
                    "Hash recherché :",
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF6B7280),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                    ),
                    child: SelectableText(
                      _currentHash,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7), // Jaune très clair
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCD34D)), // Jaune
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    color: Color(0xFFD97706), // Ambre
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _status,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFFB45309), // Ambre foncé
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text("Vérifier à nouveau"),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _primaryColor,
                    side: BorderSide(color: _primaryColor),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _refreshVerification,
                ),
                const SizedBox(width: 16),
                ElevatedButton.icon(
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text("Retour"),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 24, vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    elevation: 2,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    ));
  }

  // Fonction utilitaire pour afficher une adresse Ethereum plus courte
  String _truncateAddress(String address) {
    if (address.length <= 10) return address;
    return "${address.substring(0, 6)}...${address.substring(address.length - 4)}";
  }
}
