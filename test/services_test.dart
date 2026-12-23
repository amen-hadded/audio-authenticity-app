import 'package:audio_authenticity_app/services/blockchain_service.dart';
import 'package:audio_authenticity_app/services/server_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:web3dart/web3dart.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('l\'adresse du serveur se change et prévient les écrans', () {
    final service = ServerService();
    var notified = 0;
    service.addListener(() => notified++);
    service.updateServerUrl('http://192.0.2.1:5000');
    expect(service.serverUrl, 'http://192.0.2.1:5000');
    expect(notified, 1);
  });

  test('sans configuration, la blockchain donne une erreur claire', () async {
    final service = BlockchainService();
    expect(BlockchainService.isConfigured, isFalse);
    await expectLater(
      service.storeData('hash', 'texte'),
      throwsA(predicate((e) => '$e'.contains('config.example.json'))),
    );
    service.dispose();
  });

  test('l\'interface du contrat contient les deux fonctions utilisées', () async {
    final abi = await rootBundle.loadString('assets/contract_abi.json');
    final contract = ContractAbi.fromJson(abi, 'DataStorage');
    expect(contract.functions.map((f) => f.name), containsAll(['storeData', 'getData']));
  });
}
