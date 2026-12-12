import 'package:carnet_credit/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un écran qui ne dépend de rien : sans reconstruireTout, il garderait
/// ses textes dans l'ancienne langue (le bug de l'accueil mélangé).
class _Ecran extends StatelessWidget {
  const _Ecran(this.cle);
  final String cle;

  @override
  Widget build(BuildContext context) => Text(t(cle));
}

class _Appli extends StatefulWidget {
  const _Appli();

  @override
  State<_Appli> createState() => _AppliState();
}

class _AppliState extends State<_Appli> {
  @override
  void initState() {
    super.initState();
    langue.addListener(_surLangue);
  }

  @override
  void dispose() {
    langue.removeListener(_surLangue);
    super.dispose();
  }

  void _surLangue() {
    setState(() {});
    reconstruireTout(context);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        locale: Locale(langue.value),
        home: const Scaffold(body: _Ecran('valider')),
      );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    langue.value = 'ar';
  });

  testWidgets('tous les textes changent de langue, écrans empilés compris',
      (tester) async {
    await tester.pumpWidget(const _Appli());
    expect(find.text('تأكيد'), findsOneWidget);

    // Un deuxième écran ouvert par-dessus l'accueil.
    Navigator.of(tester.element(find.text('تأكيد'))).push(
      MaterialPageRoute(
          builder: (_) => const Scaffold(body: _Ecran('annuler'))),
    );
    await tester.pumpAndSettle();
    expect(find.text(t('annuler')), findsOneWidget);

    await changerLangue();
    await tester.pumpAndSettle();

    expect(langue.value, 'fr');
    expect(find.text('Annuler'), findsOneWidget);
    expect(find.text('Valider', skipOffstage: false), findsOneWidget);
    expect(find.text('تأكيد', skipOffstage: false), findsNothing);
  });
}
