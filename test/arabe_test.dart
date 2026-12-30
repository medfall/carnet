import 'dart:io';

import 'package:carnet_credit/format.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => langue.value = 'ar');
  tearDown(() => langue.value = 'ar');

  test('le nom s\'accorde avec le nombre', () {
    const attendus = {
      1: 'منذ يوم واحد',
      2: 'منذ يومين',
      3: 'منذ 3 أيام',
      10: 'منذ 10 أيام',
      11: 'منذ 11 يوماً',
      99: 'منذ 99 يوماً',
      100: 'منذ 100 يوم',
      102: 'منذ 102 يوم',
      103: 'منذ 103 أيام',
      111: 'منذ 111 يوماً',
    };
    attendus.forEach((n, texte) => expect(tn('il_y_a_jours', n), texte));
    expect(tn('clients_credit', 2), 'زبونان بالدين');
    expect(tn('clients_credit', 18), '18 زبوناً بالدين');
    expect(tn('cahier_fini', 2), 'تمت إضافة سطرين إلى دفترك.');
    expect(tn('pin_faux', 2), contains('محاولتان'));
    expect(tn('sync_attente', 4), '4 في انتظار الإرسال');
  });

  test('en français', () {
    langue.value = 'fr';
    expect(tn('il_y_a_jours', 3), 'il y a 3 j');
    expect(tn('clients_credit', 1), '1 client à crédit');
    expect(tn('clients_credit', 18), '18 clients à crédit');
  });

  test('« Repris du cahier » suit la langue, le reste ne change pas', () {
    expect(descriptionAffichee('Repris du cahier'), 'من الدفتر الورقي');
    expect(descriptionAffichee('riz'), 'riz');
    expect(descriptionAffichee(null), '');
    langue.value = 'fr';
    expect(descriptionAffichee('من الدفتر الورقي'), 'Repris du cahier');
  });

  test('un guillemet ne peut pas rester seul en fin de ligne', () {
    for (final code in ['fr', 'ar']) {
      langue.value = code;
      expect(t('cahier_intro'), isNot(matches(RegExp('« | »'))));
      expect(t('employe_info'), isNot(matches(RegExp('« | »'))));
    }
  });

  test('chaque nom à accorder existe, et tn() est utilisé là où il faut', () {
    final source = File('lib/i18n.dart').readAsStringSync();
    final accordes = <String>{};
    var cle = '';
    for (final ligne in source.substring(source.indexOf('const _textes')).split('\n')) {
      cle = RegExp(r"^  '(\w+)': \{").firstMatch(ligne)?[1] ?? cle;
      if (ligne.contains('{n:')) accordes.add(cle);
    }
    expect(accordes, contains('il_y_a_jours'));
    for (final cle in accordes) {
      for (final code in ['fr', 'ar']) {
        langue.value = code;
        for (final n in [0, 1, 2, 3, 11, 100]) {
          expect(tn(cle, n), isNot(contains('{n')), reason: cle);
        }
      }
    }
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      final code = f.readAsStringSync();
      for (final cle in accordes) {
        expect(code, isNot(matches(RegExp("\\bt\\('$cle'\\)"))), reason: '${f.path} : $cle');
      }
    }
  });

  test('un numéro au milieu d\'un texte arabe est isolé', () {
    expect(isoler('+222 22'), '\u2066+222 22\u2069');
    expect(isoler(''), '');
  });
}
