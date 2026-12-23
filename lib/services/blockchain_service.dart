// ignore_for_file: deprecated_member_use

import 'package:flutter/services.dart' show rootBundle;
import 'package:web3dart/web3dart.dart';
import 'package:http/http.dart';
import 'package:bip39/bip39.dart' as bip39;
import 'package:hdkey/hdkey.dart';
import 'package:hex/hex.dart';

class BlockchainService {
  // Valeurs fournies au lancement par --dart-define-from-file=config.json.
  // Aucune clé ne doit être écrite dans le code.
  static const String rpcUrl = String.fromEnvironment('SEPOLIA_RPC_URL');
  static const String mnemonic = String.fromEnvironment('WALLET_MNEMONIC');
  static const String contractAddress =
      String.fromEnvironment('CONTRACT_ADDRESS');

  static bool get isConfigured =>
      rpcUrl.isNotEmpty && mnemonic.isNotEmpty && contractAddress.isNotEmpty;

  // ID de la chaîne Sepolia
  static const int _sepoliaChainId = 11155111;

  // Dérivation path pour Ethereum
  static const String _ethereumDerivationPath = "m/44'/60'/0'/0/0";

  late final Web3Client _client = Web3Client(rpcUrl, Client());
  late final Credentials _credentials =
      _generatePrivateKeyFromMnemonic(mnemonic);
  late final EthereumAddress _contractAddr =
      EthereumAddress.fromHex(contractAddress);
  late DeployedContract _contract;
  bool _isContractLoaded = false;

  /// Convertit une phrase mnémonique en clé privée hexadécimale
  EthPrivateKey _generatePrivateKeyFromMnemonic(String mnemonic) {
    if (!bip39.validateMnemonic(mnemonic)) {
      throw Exception("Phrase mnémonique invalide !");
    }
    try {
      final seed = bip39.mnemonicToSeed(mnemonic);
      final hdKey = HDKey.fromMasterSeed(seed);
      final privateKey = hdKey.derive(_ethereumDerivationPath).privateKey;

      if (privateKey == null) {
        throw Exception("Échec de la génération de clé privée");
      }

      final privateKeyHex = HEX.encode(privateKey);
      return EthPrivateKey.fromHex(privateKeyHex);
    } catch (e) {
      throw Exception(
          "Erreur lors de la génération de la clé privée: ${e.toString()}");
    }
  }

  /// Charge l'ABI et crée une instance du contrat
  Future<void> loadContract() async {
    if (_isContractLoaded) return;
    if (!isConfigured) {
      throw Exception(
          "Blockchain non configurée : voir config.example.json et le README.");
    }

    try {
      String abiCode = await rootBundle.loadString('assets/contract_abi.json');
      _contract = DeployedContract(
        ContractAbi.fromJson(abiCode, "DataStorage"),
        _contractAddr,
      );
      _isContractLoaded = true;
    } catch (e) {
      throw Exception("Erreur lors du chargement du contrat: ${e.toString()}");
    }
  }

  /// Vérifie si le contrat est chargé et le charge si nécessaire
  Future<void> _ensureContractLoaded() async {
    if (!_isContractLoaded) {
      await loadContract();
    }
  }

  /// Appelle la fonction storeData du contrat avec optimisation des coûts
  Future<String> storeData(String hash, String text) async {
    await _ensureContractLoaded();

    try {
      final storeFunction = _contract.function('storeData');
      final userAddress = await _credentials.extractAddress();

      // Récupérer le gas price actuel avec une petite réduction
      final gasPrice = await _getOptimizedGasPrice();

      // Estimer la limite de gaz pour cette transaction
      final gasLimit = await _estimateGas(
        storeFunction,
        [hash, text],
        userAddress,
      );

      final transaction = Transaction.callContract(
        contract: _contract,
        function: storeFunction,
        parameters: [hash, text],
        from: userAddress,
        gasPrice: gasPrice,
        maxGas: gasLimit,
      );

      // Envoi avec retry en cas d'échec
      return await _sendTransactionWithRetry(transaction);
    } catch (e) {
      throw Exception("Erreur lors du stockage des données: ${e.toString()}");
    }
  }

  /// Récupère les données de l'utilisateur actuel
  Future<List<dynamic>> getUserData() async {
    await _ensureContractLoaded();

    try {
      final getDataFunction = _contract.function('getData');
      final userAddress = await _credentials.extractAddress();

      final result = await _client.call(
        contract: _contract,
        function: getDataFunction,
        params: [userAddress],
      );

      if (result.isEmpty || result[0].isEmpty) {
        return [];
      }

      return result[0];
    } catch (e) {
      throw Exception(
          "Erreur lors de la récupération des données utilisateur: ${e.toString()}");
    }
  }

  /// Récupère les données d'une adresse spécifique
  Future<List<dynamic>> getDataForAddress(String address) async {
    await _ensureContractLoaded();

    try {
      // Validation basique de l'adresse
      if (!address.startsWith('0x') || address.length != 42) {
        throw Exception("Format d'adresse Ethereum invalide");
      }

      final getDataFunction = _contract.function('getData');
      final targetAddress = EthereumAddress.fromHex(address);

      final result = await _client.call(
        contract: _contract,
        function: getDataFunction,
        params: [targetAddress],
      );

      if (result.isEmpty || result[0].isEmpty) {
        return [];
      }

      return result[0];
    } catch (e) {
      throw Exception(
          "Erreur lors de la récupération des données pour l'adresse $address: ${e.toString()}");
    }
  }

  /// Estime la limite de gaz pour une transaction
  Future<int> _estimateGas(
    ContractFunction function,
    List<dynamic> parameters,
    EthereumAddress from,
  ) async {
    try {
      final estimate = await _client.estimateGas(
        sender: from,
        to: _contractAddr,
        data: function.encodeCall(parameters),
      );

      // Ajouter une marge de sécurité de 10%
      // Conversion correcte de BigInt vers int avec une marge de 10%
      return (estimate * BigInt.from(110) ~/ BigInt.from(100)).toInt();
    } catch (e) {
      // En cas d'échec, utiliser une valeur par défaut raisonnable
      return 300000; // Valeur par défaut raisonnable pour storeData
    }
  }

  /// Récupère le prix du gaz optimisé
  Future<EtherAmount> _getOptimizedGasPrice() async {
    try {
      // Récupérer le prix du gaz actuel
      final currentGasPrice = await _client.getGasPrice();

      // Utiliser un prix légèrement plus bas (95%) pour économiser des frais
      // Division correcte de BigInt
      final optimizedWei =
          (currentGasPrice.getInWei * BigInt.from(95)) ~/ BigInt.from(100);

      return EtherAmount.fromUnitAndValue(EtherUnit.wei, optimizedWei);
    } catch (e) {
      // En cas d'échec, utiliser une valeur par défaut raisonnable
      return EtherAmount.fromUnitAndValue(
        EtherUnit.gwei,
        BigInt.from(10), // 10 Gwei
      );
    }
  }

  /// Envoie une transaction avec mécanisme de retry
  Future<String> _sendTransactionWithRetry(Transaction transaction) async {
    int attempts = 0;
    const maxAttempts = 3;

    while (attempts < maxAttempts) {
      try {
        return await _client.sendTransaction(
          _credentials,
          transaction,
          chainId: _sepoliaChainId,
          fetchChainIdFromNetworkId: false,
        );
      } catch (e) {
        attempts++;
        if (attempts >= maxAttempts) {
          throw Exception(
              "Échec après $maxAttempts tentatives: ${e.toString()}");
        }
        // Attendre avant de réessayer (backoff exponentiel)
        await Future.delayed(Duration(seconds: 2 * attempts));
      }
    }

    throw Exception(
        "Impossible d'envoyer la transaction après plusieurs tentatives");
  }

  /// Ferme proprement les connexions
  void dispose() {
    if (isConfigured) _client.dispose();
  }
}
