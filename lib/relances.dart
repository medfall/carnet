import 'package:timezone/timezone.dart' as tz;

import 'format.dart';
import 'reglages.dart';

/// Nombre de jours d'alertes programmés à l'avance, après aujourd'hui. L'iPhone en garde 64 au plus.
const joursProgrammes = 30;

/// Ce qu'il faut savoir d'un client pour prévoir quand il sera à relancer.
class SituationClient {
  const SituationClient({required this.solde, this.sansPaiementDepuis, this.dernierRappel});

  final int solde;

  /// Dates ISO : dernier paiement (sinon dernier crédit), et dernier rappel envoyé.
  final String? sansPaiementDepuis;
  final String? dernierRappel;

  /// À relancer à l'instant [au] (par défaut : maintenant), si rien ne change d'ici là.
  bool estARelancer(int seuil, {DateTime? au}) => aRelancer(
        solde: solde,
        joursSansPaiement: joursDepuis(sansPaiementDepuis, au: au),
        joursDepuisRappel: joursDepuis(dernierRappel, au: au),
        seuil: seuil,
      );
}

/// L'alerte d'un jour : combien de clients à relancer, et ce qu'ils doivent.
typedef Alerte = ({tz.TZDateTime quand, int nb, int montant});

/// Les prochaines alertes, une par jour jusqu'à [joursProgrammes] jours d'ici, chacune avec les clients
/// qui seront à relancer ce jour-là. [Alerte.nb] vaut 0 les jours sans retard.
List<Alerte> prevoirAlertes(
  List<SituationClient> clients, {
  required tz.TZDateTime maintenant,
  required int heure,
  required int minute,
  required int seuil,
}) {
  // Par le calendrier, pas en ajoutant 24 h : l'heure reste la même si le pays
  // passe à l'heure d'été.
  tz.TZDateTime le(int jour) => tz.TZDateTime(
      maintenant.location, maintenant.year, maintenant.month, maintenant.day + jour, heure, minute);
  // L'heure est déjà passée aujourd'hui : on commence demain.
  final debut = le(0).isAfter(maintenant) ? 0 : 1;
  return [
    for (var i = debut; i <= joursProgrammes; i++) _prevoir(clients, le(i), seuil),
  ];
}

Alerte _prevoir(List<SituationClient> clients, tz.TZDateTime quand, int seuil) {
  var nb = 0;
  var montant = 0;
  for (final c in clients) {
    if (!c.estARelancer(seuil, au: quand)) continue;
    nb++;
    montant += c.solde;
  }
  return (quand: quand, nb: nb, montant: montant);
}
