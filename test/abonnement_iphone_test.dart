import 'package:carnet_credit/abonnement.dart';
import 'package:carnet_credit/i18n.dart';
import 'package:carnet_credit/screens/abonnement_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Règle Apple 3.1.1 : sur iPhone, rien ne doit mener à un code d'activation.
void main() {
  Future<void> ouvrirLimite(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => afficherLimiteAtteinte(context,
              message: 'limite', boutiqueId: 'b1', estPatron: true),
          child: const Text('ouvrir'),
        ),
      ),
    ));
    await tester.tap(find.text('ouvrir'));
    await tester.pumpAndSettle();
    expect(find.text(t('fermer')), findsOneWidget);
  }

  testWidgets('iPhone : pas de bouton vers l\'abonnement', (tester) async {
    expect(abonnementVisible, isFalse);
    await ouvrirLimite(tester);
    expect(find.text(t('voir_abonnement')), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('Android : pas de bouton non plus (règle Paiements de Google Play)', (tester) async {
    expect(abonnementVisible, isFalse);
    await ouvrirLimite(tester);
    expect(find.text(t('voir_abonnement')), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
