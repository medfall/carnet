import 'dart:ffi';
import 'dart:io';

import 'package:carnet_credit/db/requetes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powersync_sqlcipher/sqlite3.dart';
import 'package:powersync_sqlcipher/sqlite3_common.dart';
import 'package:powersync_sqlcipher/sqlite3_open.dart';

void main() {
  late CommonDatabase base;

  setUp(() {
    if (Platform.isLinux) {
      open.overrideFor(OperatingSystem.linux, () => DynamicLibrary.open('libsqlite3.so.0'));
    }
    base = sqlite3.openInMemory()
      ..execute('CREATE TABLE clients (id, nom, telephone, plafond_credit_mru, boutique_id, archive)')
      ..execute('CREATE TABLE operations '
          '(id, client_id, type, montant_mru, saisi_le, annule_operation_id)')
      ..execute('CREATE TABLE rappels (client_id, envoye_le)')
      ..execute("INSERT INTO clients VALUES ('c', 'Test A', NULL, NULL, 'b', 0)");
  });
  tearDown(() => base.dispose());

  void noter(String id, String type, String le, [String? annule]) => base.execute(
      'INSERT INTO operations VALUES (?, ?, ?, 100, ?, ?)', [id, 'c', type, le, annule]);

  test('une opération annulée ne change pas les dates du retard', () {
    noter('1', 'credit', '2027-01-02T15:00:00Z');
    noter('2', 'annulation', '2027-01-02T15:01:00Z', '1');
    noter('3', 'credit', '2026-12-13T12:00:00Z');
    noter('4', 'paiement', '2027-01-02T15:02:00Z');
    noter('5', 'annulation', '2027-01-02T15:03:00Z', '4');

    final ligne = base.select(sqlSoldesClients, ['b']).single;
    expect(ligne['solde'], 100);
    expect(ligne['dernier_credit_le'], '2026-12-13T12:00:00Z');
    expect(ligne['dernier_paiement_le'], isNull);
  });
}
