import 'package:flutter/material.dart';

import '../format.dart';
import '../historique.dart';
import '../i18n.dart';
import '../mes_dettes.dart';
import '../monnaie.dart';
import '../notifications.dart';
import '../push.dart';
import '../reglages.dart';
import '../securite.dart';
import '../theme.dart';
import '../widgets/entree_menu.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/historique_operations.dart';
import '../widgets/reglage_notif_client.dart';
import '../widgets/signature_beltech.dart';
import 'supprimer_compte.dart';

/// Espace client : ce que je dois, boutique par boutique. Lecture seule.
class MesDettesScreen extends StatefulWidget {
  const MesDettesScreen({
    super.key,
    this.initiales,
    this.onOuvrirBoutique,
    this.charger = chargerMesDettes,
    this.lireLocales = lireMesDettesLocales,
  });

  /// Dettes déjà chargées, pour ne pas les redemander à l'ouverture.
  final MesDettes? initiales;

  /// Renseigné quand cet écran est l'accueil (la personne n'a pas de boutique) :
  /// affiche le menu du compte et « Créer ma boutique ».
  final VoidCallback? onOuvrirBoutique;

  final Future<MesDettes> Function() charger;
  final Future<MesDettes?> Function() lireLocales;

  @override
  State<MesDettesScreen> createState() => _MesDettesScreenState();
}

class _MesDettesScreenState extends State<MesDettesScreen> with WidgetsBindingObserver {
  late MesDettes? _dettes = widget.initiales;
  bool _occupe = false;
  bool _echec = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    creditRecu.addListener(_actualiser);
    _demarrer();
    _demanderNotifications();
  }

  /// Demandée ici, où elle sert : être prévenu quand un crédit est noté.
  static bool _autorisationDemandee = false;

  Future<void> _demanderNotifications() async {
    if (_autorisationDemandee || !pushDisponible || !notifCredit.value) return;
    _autorisationDemandee = true;
    await demanderAutorisation();
    await inscrireTelephone();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    creditRecu.removeListener(_actualiser);
    super.dispose();
  }

  /// De retour dans l'appli : le boutiquier a pu noter un paiement entre-temps.
  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat == AppLifecycleState.resumed) _actualiser();
  }

  Future<void> _demarrer() async {
    if (_dettes == null) {
      final locales = await widget.lireLocales();
      if (mounted && _dettes == null) setState(() => _dettes = locales);
    }
    await _actualiser();
  }

  Future<void> _actualiser() async {
    if (_occupe || !mounted) return;
    setState(() => _occupe = true);
    try {
      final d = await widget.charger();
      if (mounted) {
        setState(() {
          _dettes = d;
          _echec = false;
        });
      }
    } catch (e) {
      debugPrint('mes_dettes : $e');
      if (mounted) setState(() => _echec = true);
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  void _menu(String choix) {
    switch (choix) {
      case 'boutique':
        widget.onOuvrirBoutique?.call();
      case 'a_propos':
        afficherAPropos(context);
      case 'deconnexion':
        quitterAppli();
      case 'supprimer_compte':
        supprimerMonCompte(context, cleTexte: 'supprimer_compte_client');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _dettes;
    final estAccueil = widget.onOuvrirBoutique != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(t('mes_dettes')),
        actions: [
          if (pushDisponible) const BoutonNotifClient(),
          const BoutonLangue(),
          if (estAccueil)
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                entreeMenu('boutique', Icons.storefront_outlined, t('creer_boutique')),
                entreeMenu('a_propos', Icons.info_outline, t('a_propos')),
                entreeMenu('deconnexion', Icons.logout, t('deconnexion')),
                entreeMenu('supprimer_compte', Icons.delete_outline, t('supprimer_compte')),
              ],
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _actualiser,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            if (d != null) _EnteteTotal(dettes: d),
            if (_echec) _Avis(onReessayer: _occupe ? null : _actualiser),
            if (d == null && !_echec)
              const Padding(
                padding: EdgeInsets.all(48),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (d != null && d.boutiques.isEmpty)
              Padding(
                padding: const EdgeInsets.all(32),
                child: Text(t('aucune_dette'), textAlign: TextAlign.center),
              ),
            if (d != null)
              for (final b in d.boutiques) ...[
                _LigneBoutique(
                  dette: b,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => DetteBoutiqueScreen(dette: b),
                  )),
                ),
                const Divider(height: 1),
              ],
          ],
        ),
      ),
    );
  }
}

class _EnteteTotal extends StatelessWidget {
  const _EnteteTotal({required this.dettes});

  final MesDettes dettes;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: vert,
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('vous_devez'), style: const TextStyle(color: Colors.white, fontSize: 16)),
          _Montant(dettes.total,
              style: const TextStyle(
                  color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
          Text(tn('dans_n_boutiques', dettes.nbBoutiquesDues),
              style: const TextStyle(color: Colors.white, fontSize: 16)),
          const SizedBox(height: 8),
          Text(t('mis_a_jour_le').replaceAll('{date}', dateCourte(dettes.recuLe)),
              style: const TextStyle(color: Colors.white, fontSize: 14)),
        ],
      ),
    );
  }
}

/// Pas de réponse du serveur : on le dit, et on garde la dernière copie affichée.
class _Avis extends StatelessWidget {
  const _Avis({required this.onReessayer});

  final VoidCallback? onReessayer;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: rouge.withValues(alpha: 0.06),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, color: rouge),
          const SizedBox(width: 12),
          Expanded(child: Text(t('dettes_hors_ligne'))),
          TextButton(onPressed: onReessayer, child: Text(t('actualiser'))),
        ],
      ),
    );
  }
}

class _LigneBoutique extends StatelessWidget {
  const _LigneBoutique({required this.dette, required this.onTap});

  final DetteBoutique dette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final b = dette;
    final paye = b.dernierPaiementLe;
    return ListTile(
      onTap: onTap,
      minVerticalPadding: 12,
      // « Avance » et les deux monnaies : trois lignes à droite.
      isThreeLine: b.solde < 0,
      leading: CircleAvatar(
        backgroundColor: vert.withValues(alpha: 0.12),
        foregroundColor: vert,
        child: const Icon(Icons.storefront_outlined),
      ),
      title: Text(b.nom, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      subtitle: Text(paye == null
          ? t('aucun_paiement')
          : t('dernier_paiement_le').replaceAll('{date}', dateCourte(paye))),
      // Réduit plutôt que coupé si le téléphone affiche de gros caractères.
      trailing: FittedBox(fit: BoxFit.scaleDown, child: _Solde(b.solde)),
    );
  }
}

class _Solde extends StatelessWidget {
  const _Solde(this.solde);

  final int solde;

  @override
  Widget build(BuildContext context) {
    const gras = FontWeight.w700;
    if (solde == 0) {
      return Text(t('solde_nul'),
          style: const TextStyle(fontSize: 16, fontWeight: gras, color: Colors.black45));
    }
    if (solde > 0) {
      return _Montant(solde,
          style: const TextStyle(fontSize: 16, fontWeight: gras, color: rouge));
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(t('avance'), style: const TextStyle(fontSize: 12, color: vert)),
        _Montant(-solde,
            style: const TextStyle(fontSize: 16, fontWeight: gras, color: vert)),
      ],
    );
  }
}

/// Le détail chez un boutiquier : ce qui est dû, ce qui est payé, et quand.
class DetteBoutiqueScreen extends StatelessWidget {
  const DetteBoutiqueScreen({super.key, required this.dette});

  final DetteBoutique dette;

  @override
  Widget build(BuildContext context) {
    final b = dette;
    return Scaffold(
      appBar: AppBar(title: Text(b.nom)),
      body: HistoriqueOperations(
        lignes: suivreCredits(b.lignes),
        deuxMonnaies: true,
        entete: [
          Container(
            width: double.infinity,
            color: vert,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t(b.solde < 0 ? 'boutique_vous_doit' : 'vous_devez'),
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
                _Montant(b.solde.abs(),
                    style: const TextStyle(
                        color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(child: _Chiffre(t('total_pris'), b.totalCredits)),
                    Expanded(child: _Chiffre(t('total_paye'), b.totalPaye)),
                  ],
                ),
              ],
            ),
          ),
        ],
        pied: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(t('dette_erreur_info'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _Chiffre extends StatelessWidget {
  const _Chiffre(this.titre, this.montant);

  final String titre;
  final int montant;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titre, style: const TextStyle(color: Colors.white, fontSize: 15)),
        _Montant(montant,
            style: const TextStyle(
                color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/// Un montant dans les deux monnaies : MRO comme chez le boutiquier, et MRU
/// dessous, comme à la banque. Le client n'a rien à convertir.
class _Montant extends StatelessWidget {
  const _Montant(this.montant, {required this.style});

  final int montant; // en MRU, comme enregistré
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(
          text: montantEn(Monnaie.mro, montant),
          style: style,
          children: [
            TextSpan(
              text: '\n${montantEn(Monnaie.mru, montant)}',
              style: TextStyle(
                fontSize: (style.fontSize! * 0.6).clamp(12, 20),
                fontWeight: FontWeight.w400,
                color: style.color?.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
        textDirection: TextDirection.ltr,
      );
}
