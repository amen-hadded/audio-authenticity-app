import 'package:flutter/material.dart';
import 'package:audio_authenticity_app/services/blockchain_service.dart';
import 'dart:async';

class BlockchainDataScreen extends StatefulWidget {
  const BlockchainDataScreen({Key? key}) : super(key: key);

  @override
  // ignore: library_private_types_in_public_api
  _BlockchainDataScreenState createState() => _BlockchainDataScreenState();
}

class _BlockchainDataScreenState extends State<BlockchainDataScreen> {
  bool _isLoading = true;
  String _status = "Récupération des données depuis la blockchain...";
  List<Map<String, dynamic>> _blockchainData = [];
  late final BlockchainService blockchainService;

  // Compteur pour suivre les tentatives
  // Completer pour permettre l'annulation propre des opérations
  Completer<void>? _operationCompleter;

  @override
  void initState() {
    super.initState();
    // Création du service blockchain
    blockchainService = BlockchainService();
    // Utilisation d'un microtask pour ne pas bloquer l'UI thread
    _scheduleInitialization();
  }

  void _scheduleInitialization() {
    // Utiliser un délai très court pour permettre à l'UI de se construire complètement
    Future.delayed(const Duration(milliseconds: 50), () {
      if (mounted) {
        _safelyFetchData();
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

  // Méthode sécurisée pour récupérer les données sans bloquer le débogage
  Future<void> _safelyFetchData() async {
    // Annuler toute opération précédente
    _cancelOperation();

    // Créer un nouveau completer
    _operationCompleter = Completer<void>();

    if (mounted) {
      setState(() {
        _isLoading = true;
        _status = "Récupération des données depuis la blockchain...";
      });
    }

    // Lancer une opération non-bloquante
    _nonBlockingFetchData().then((_) {
      if (!_operationCompleter!.isCompleted) {
        _operationCompleter!.complete();
      }
    }).catchError((error) {
      if (mounted && !_operationCompleter!.isCompleted) {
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
  Future<void> _nonBlockingFetchData() async {
    try {
      // Essayer de charger le contrat (avec protection contre le blocage)
      await _loadContractWithRetry();

      // Si nous sommes toujours montés et l'opération n'a pas été annulée
      if (!mounted ||
          _operationCompleter == null ||
          _operationCompleter!.isCompleted) {
        return;
      }

      // Récupérer les données
      final result = await _getUserDataWithRetry();

      // Si démontés entre-temps, ne rien faire
      if (!mounted ||
          _operationCompleter == null ||
          _operationCompleter!.isCompleted) {
        return;
      }

      if (result.isEmpty) {
        setState(() {
          _blockchainData = [];
          _isLoading = false;
          _status = "Aucune donnée trouvée pour cette adresse";
        });
        return;
      }

      // Formater les données
      final formattedData = _formatBlockchainData(result);

      // Mettre à jour l'état si nous sommes toujours montés
      if (mounted) {
        setState(() {
          _blockchainData = formattedData;
          _isLoading = false;
          _status = "Données récupérées avec succès";
        });
      }
    } catch (e) {
      // Ne pas bloquer en cas d'erreur
      if (mounted) {
        setState(() {
          _isLoading = false;
          _status = "Erreur lors de la récupération: $e";
        });
      }
      rethrow; // Propager l'erreur pour la gestion dans _safelyFetchData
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

  // Fonction pour formater les données blockchain de manière robuste
  List<Map<String, dynamic>> _formatBlockchainData(List<dynamic> rawData) {
    final formattedData = <Map<String, dynamic>>[];

    try {
      for (var record in rawData) {
        // Gestion sécurisée des types et conversions
        String hash = '';
        String text = '';
        String owner = '';
        DateTime timestamp;

        try {
          hash = record[0]?.toString() ?? '';
          text = record[1]?.toString() ?? '';
          owner = record[2]?.toString() ?? '';

          // Conversion du timestamp avec gestion des erreurs
          if (record[3] is BigInt) {
            timestamp = DateTime.fromMillisecondsSinceEpoch(
                (record[3] as BigInt).toInt() * 1000);
          } else if (record[3] is int) {
            timestamp = DateTime.fromMillisecondsSinceEpoch(record[3] * 1000);
          } else {
            timestamp = DateTime.now(); // Valeur par défaut
          }
        } catch (e) {
          // En cas d'erreur de conversion, utiliser des valeurs par défaut
          timestamp = DateTime.now();
          // Log de l'erreur optionnel ici
        }

        formattedData.add({
          'hash': hash,
          'text': text,
          'owner': owner,
          'timestamp': timestamp,
        });
      }
    } catch (e) {
      // En cas d'erreur générale dans le formatage, renvoyer ce qu'on a
      // et ne pas bloquer le processus
    }

    return formattedData;
  }

  // Méthode pour rafraîchir les données
  Future<void> _refreshData() async {
    await _safelyFetchData();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text("Registre Blockchain"),
        elevation: 0,
        centerTitle: true,
        actions: [
          // Bouton d'annulation visible pendant le chargement
          if (_isLoading)
            IconButton(
              icon: const Icon(Icons.cancel_outlined),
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
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: SafeArea(
          child: _isLoading
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 60,
                        height: 60,
                        child: CircularProgressIndicator(
                          strokeWidth: 3,
                          valueColor: AlwaysStoppedAnimation<Color>(
                              theme.colorScheme.primary),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32.0),
                        child: Text(
                          _status,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: theme.colorScheme.onSurface.withOpacity(0.8),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      ElevatedButton.icon(
                        onPressed: () {
                          _cancelOperation();
                          setState(() {
                            _isLoading = false;
                            _status = "Opération annulée";
                          });
                        },
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text("Annuler"),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : _blockchainData.isEmpty
                  ? Center(
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 500),
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.dns_outlined,
                              size: 64,
                              color:
                                  theme.colorScheme.onSurface.withOpacity(0.5),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              "Aucune donnée disponible",
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 32.0),
                              child: Text(
                                _status,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurface
                                      .withOpacity(0.7),
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),
                            ElevatedButton.icon(
                              onPressed: _refreshData,
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text("Actualiser"),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 24, vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                          color: theme.colorScheme.primary.withOpacity(0.05),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      "Transactions sécurisées",
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      "${_blockchainData.length} entrées trouvées",
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: theme.colorScheme.onSurface,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.refresh_rounded),
                                onPressed: _isLoading ? null : _refreshData,
                                tooltip: "Actualiser les données",
                                color: theme.colorScheme.primary,
                              ),
                            ],
                          ),
                        ),
                        Divider(
                            height: 1,
                            thickness: 1,
                            color: theme.dividerColor.withOpacity(0.1)),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: ListView.builder(
                              padding:
                                  const EdgeInsets.only(top: 16, bottom: 24),
                              itemCount: _blockchainData.length,
                              itemBuilder: (context, index) {
                                final data = _blockchainData[index];
                                final date = data['timestamp'] as DateTime;
                                final formattedDate =
                                    "${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}";

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 16),
                                  elevation: 1,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    side: BorderSide(
                                      color: theme.colorScheme.outline
                                          .withOpacity(0.1),
                                      width: 1,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16.0),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: theme.colorScheme.primary
                                                    .withOpacity(0.1),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Icon(
                                                Icons.verified_outlined,
                                                size: 20,
                                                color:
                                                    theme.colorScheme.primary,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    "Transaction #${index + 1}",
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 16,
                                                      color: theme.colorScheme
                                                          .onSurface,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    formattedDate,
                                                    style: TextStyle(
                                                      fontSize: 13,
                                                      color: theme
                                                          .colorScheme.onSurface
                                                          .withOpacity(0.6),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 16),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.surface,
                                            borderRadius:
                                                BorderRadius.circular(8),
                                            border: Border.all(
                                              color: theme.colorScheme.outline
                                                  .withOpacity(0.1),
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    "CONTENU",
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: theme
                                                          .colorScheme.primary,
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              Text(
                                                data['text'],
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.onSurface
                                                .withOpacity(0.03),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons.fingerprint,
                                                    size: 14,
                                                    color: theme
                                                        .colorScheme.onSurface
                                                        .withOpacity(0.6),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    "HASH",
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: theme
                                                          .colorScheme.onSurface
                                                          .withOpacity(0.6),
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              SelectableText(
                                                data['hash'],
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 13,
                                                  color: theme
                                                      .colorScheme.onSurface
                                                      .withOpacity(0.8),
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Row(
                                                children: [
                                                  Icon(
                                                    Icons.person_outline,
                                                    size: 14,
                                                    color: theme
                                                        .colorScheme.onSurface
                                                        .withOpacity(0.6),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Text(
                                                    "PROPRIÉTAIRE",
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: theme
                                                          .colorScheme.onSurface
                                                          .withOpacity(0.6),
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 8),
                                              SelectableText(
                                                _truncateAddress(
                                                    data['owner'].toString()),
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 13,
                                                  color: theme
                                                      .colorScheme.onSurface
                                                      .withOpacity(0.8),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
        ),
      ),
      floatingActionButton: !_isLoading && _blockchainData.isNotEmpty
          ? FloatingActionButton(
              onPressed: _refreshData,
              tooltip: 'Actualiser',
              child: const Icon(Icons.refresh_rounded),
            )
          : null,
    );
  }

  // Fonction utilitaire pour afficher une adresse Ethereum plus courte
  String _truncateAddress(String address) {
    if (address.length <= 10) return address;
    return "${address.substring(0, 6)}...${address.substring(address.length - 4)}";
  }
}
