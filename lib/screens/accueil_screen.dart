import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../db/database.dart';
import '../db/requetes.dart';
import '../format.dart';
import '../i18n.dart';
import '../notifications.dart';
import '../push.dart';
import '../reglages.dart';
import '../securite.dart';
import '../theme.dart';
import '../widgets/signature_beltech.dart';
import '../widgets/erreurs_sync.dart';
import '../widgets/etat_sync.dart';
import 'abonnement_screen.dart';
import 'cahier_screen.dart';
import 'client_form.dart';
import 'client_screen.dart';
import 'equipe_screen.dart';
import 'mes_dettes_screen.dart';
import 'reglages_screen.dart';
import 'supprimer_compte.dart';

/// Écran principal : qui me doit quoi.
class AccueilScreen extends StatefulWidget {
  const AccueilScreen({
    super.key,
    required this.boutiqueId,
    required this.boutiqueNom,
    required this.estPatron,
  });

  final String boutiqueId;
  final String boutiqueNom;
  final bool estPatron;

  @override
  State<AccueilScreen> createState() => _AccueilScreenState();
}

class _AccueilScreenState extends State<AccueilScreen> {
  String _recherche = '';

  /// Vrai : la liste ne montre que les clients à relancer.
  bool _filtreRelance = false;

  @override
  void initState() {
    super.initState();
    ouvrirRelances.addListener(_surNotification);
    ouvrirMesDettes.addListener(_surCreditAnnonce);
    seuilRetard.addListener(_rafraichir);
    rappelActif.addListener(_rafraichir);
    rappelHeure.addListener(_rafraichir);
    _surNotification();
    WidgetsBinding.instance.addPostFrameCallback((_) => _surCreditAnnonce());
  }

  /// L'autorisation des notifications n'est demandée qu'au moment où elle sert :
  /// la première fois qu'un client est à relancer (une fois par lancement).
  static bool _autorisationDemandee = false;

  @override
  void dispose() {
    ouvrirRelances.removeListener(_surNotification);
    ouvrirMesDettes.removeListener(_surCreditAnnonce);
    seuilRetard.removeListener(_rafraichir);
    rappelActif.removeListener(_rafraichir);
    rappelHeure.removeListener(_rafraichir);
    super.dispose();
  }

  void _rafraichir() {
    if (mounted) setState(() {});
  }

  /// Le boutiquier a touché la notification : on affiche les clients à relancer.
  void _surNotification() {
    if (!ouvrirRelances.value) return;
    ouvrirRelances.value = false;
    if (mounted) setState(() => _filtreRelance = true);
  }

  bool _dettesOuvertes = false;

  /// Le boutiquier doit aussi de l'argent ailleurs, et a touché l'annonce d'un crédit.
  void _surCreditAnnonce() {
    if (!mounted || !ouvrirMesDettes.value) return;
    ouvrirMesDettes.value = false;
    if (!_dettesOuvertes) _ouvrirMesDettes();
  }

  Future<void> _ouvrirMesDettes() async {
    _dettesOuvertes = true;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => const MesDettesScreen(),
    ));
    _dettesOuvertes = false;
  }

  late final Stream _clients =
      db.watch(sqlSoldesClients, parameters: [widget.boutiqueId]);
  late final Stream<Droits> _droits = suivreDroits(widget.boutiqueId);

  Future<void> _ajouterClient() async {
    // Limite de la formule, vérifiée sur le téléphone (marche hors ligne).
    final droits = await lireDroits(widget.boutiqueId);
    final nb = await nbClientsActifs(widget.boutiqueId);
    if (!mounted) return;
    if (!droits.peutAjouterClient(nb)) {
      await afficherLimiteAtteinte(
        context,
        message: t(abonnementVisible ? 'limite_clients' : 'limite_clients_simple')
            .replaceAll('{n}', '${droits.formule.maxClients}'),
        boutiqueId: widget.boutiqueId,
        estPatron: widget.estPatron,
      );
      return;
    }
    final id =
        await afficherFormulaireClient(context, boutiqueId: widget.boutiqueId);
    if (id != null && mounted) _ouvrirClient(id);
  }

  void _reprendreCahier() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CahierScreen(
        boutiqueId: widget.boutiqueId,
        estPatron: widget.estPatron,
      ),
    ));
  }

  void _ouvrirClient(String id) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ClientScreen(
        clientId: id,
        boutiqueId: widget.boutiqueId,
        boutiqueNom: widget.boutiqueNom,
        estPatron: widget.estPatron,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
        stream: _clients,
        builder: (context, snap) => _ecran(snap),
      );

  Widget _ecran(AsyncSnapshot snap) {
    final lignes = (snap.data as List?) ?? const [];
    // Carnet encore vide : deux gros boutons au milieu de l'écran.
    final vide = snap.hasData && lignes.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.boutiqueNom),
        actions: [
          PopupMenuButton<String>(
            onSelected: (choix) {
              if (choix == 'langue') {
                changerLangue();
              } else if (choix == 'equipe') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => EquipeScreen(boutiqueId: widget.boutiqueId),
                ));
              } else if (choix == 'cahier') {
                _reprendreCahier();
              } else if (choix == 'mes_dettes') {
                _ouvrirMesDettes();
              } else if (choix == 'rappels') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => const ReglagesScreen(),
                ));
              } else if (choix == 'abonnement') {
                ouvrirAbonnement(context,
                    boutiqueId: widget.boutiqueId, estPatron: widget.estPatron);
              } else if (choix == 'a_propos') {
                afficherAPropos(context);
              } else if (choix == 'deconnexion') {
                quitterAppli();
              } else if (choix == 'supprimer_compte') {
                supprimerMonCompte(context,
                    cleTexte: widget.estPatron
                        ? 'supprimer_compte_patron'
                        : 'supprimer_compte_assistant');
              }
            },
            itemBuilder: (_) => [
              if (widget.estPatron)
                PopupMenuItem(value: 'equipe', child: Text(t('equipe'))),
              PopupMenuItem(value: 'cahier', child: Text(t('cahier'))),
              if (abonnementVisible)
                PopupMenuItem(value: 'abonnement', child: Text(t('abonnement'))),
              PopupMenuItem(value: 'rappels', child: Text(t('notifications'))),
              // Un boutiquier peut aussi devoir de l'argent à un autre.
              PopupMenuItem(value: 'mes_dettes', child: Text(t('mes_dettes'))),
              // Écrit dans l'autre langue, avec un globe : on le retrouve même
              // si l'appli est dans une langue qu'on ne lit pas.
              PopupMenuItem(
                value: 'langue',
                child: Row(children: [
                  const Icon(Icons.language, size: 20, color: Colors.black54),
                  const SizedBox(width: 8),
                  Text(t('langue_autre')),
                ]),
              ),
              PopupMenuItem(value: 'a_propos', child: Text(t('a_propos'))),
              PopupMenuItem(
                  value: 'deconnexion', child: Text(t('deconnexion'))),
              PopupMenuItem(
                  value: 'supprimer_compte',
                  child: Text(t('supprimer_compte'))),
            ],
          ),
        ],
      ),
      floatingActionButton: vide
          ? null
          : FloatingActionButton.extended(
              onPressed: _ajouterClient,
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(t('nouveau_client')),
            ),
      body: Builder(
        builder: (context) {
          var total = 0;
          var nbCredit = 0;
          for (final l in lignes) {
            final s = l['solde'] as int? ?? 0;
            if (s > 0) {
              total += s;
              nbCredit++;
            }
          }
          final seuil = seuilRetard.value;
          final relances =
              lignes.where((l) => _estARelancer(l, seuil)).toList();
          var montantRelance = 0;
          for (final l in relances) {
            montantRelance += l['solde'] as int? ?? 0;
          }
          if (snap.hasData) {
            WidgetsBinding.instance.addPostFrameCallback((_) async {
              if (relances.isNotEmpty &&
                  rappelActif.value &&
                  !_autorisationDemandee) {
                _autorisationDemandee = true;
                await demanderAutorisation();
              }
              await mettreAJourRappel(
                  nbClients: relances.length, montant: montantRelance);
            });
          }
          final filtrer = _filtreRelance && relances.isNotEmpty;
          final base = filtrer ? relances : lignes;
          final filtre = _recherche.trim().toLowerCase();
          final visibles = filtre.isEmpty
              ? base
              : base.where((l) {
                  final nom = (l['nom'] as String? ?? '').toLowerCase();
                  return nom.contains(filtre) ||
                      telephoneCorrespond(l['telephone'] as String?, filtre);
                }).toList();

          return Column(
            children: [
              Container(
                width: double.infinity,
                color: vert,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EtatSync(),
                    const SizedBox(height: 12),
                    Text(t('total_du'),
                        style: const TextStyle(color: Colors.white70)),
                    Text(mru(total),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 34,
                            fontWeight: FontWeight.w700)),
                    Text('$nbCredit ${t('clients_credit')}',
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              const BandeauErreursSync(),
              StreamBuilder<Droits>(
                stream: _droits,
                builder: (context, s) => s.data == null || !abonnementVisible
                    ? const SizedBox.shrink()
                    : _BandeauAbonnement(
                        droits: s.data!,
                        nbClients: lignes.length,
                        // Un seul bandeau à la fois : la relance passe avant une simple info.
                        urgentSeulement: relances.isNotEmpty,
                        onTap: () => ouvrirAbonnement(context,
                            boutiqueId: widget.boutiqueId,
                            estPatron: widget.estPatron),
                      ),
              ),
              if (relances.isNotEmpty)
                _BandeauRelance(
                  nb: relances.length,
                  montant: montantRelance,
                  actif: filtrer,
                  onTap: () => setState(() => _filtreRelance = !filtrer),
                ),
              // La recherche n'apparaît que lorsque la liste devient longue.
              if (lignes.length >= _seuilRecherche || _recherche.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: t('rechercher'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _recherche = v),
                  ),
                ),
              Expanded(
                child: visibles.isEmpty
                    ? Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: vide
                              ? _PremiersPas(
                                  onAjouter: _ajouterClient,
                                  onCahier: _reprendreCahier,
                                )
                              : snap.hasData
                                  ? Text(t('aucun_resultat'))
                                  : null,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: visibles.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) => _LigneClient(
                          ligne: visibles[i],
                          seuil: seuil,
                          onTap: () =>
                              _ouvrirClient(visibles[i]['id'] as String),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Carnet vide : les deux façons de commencer.
class _PremiersPas extends StatelessWidget {
  const _PremiersPas({required this.onAjouter, required this.onCahier});

  final VoidCallback onAjouter;
  final VoidCallback onCahier;

  @override
  Widget build(BuildContext context) {
    const taille = Size.fromHeight(72);
    return Column(
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: taille),
          onPressed: onAjouter,
          icon: const Icon(Icons.person_add_alt_1),
          label: Text(t('ajouter_client')),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: taille),
          onPressed: onCahier,
          icon: const Icon(Icons.menu_book_outlined),
          label: Text(t('cahier'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

/// Nombre de clients à partir duquel la barre de recherche s'affiche.
const _seuilRecherche = 10;

/// Jours sans paiement : depuis le dernier paiement, sinon depuis le dernier crédit.
int? _joursSansPaiement(dynamic l) =>
    joursDepuis(l['dernier_paiement_le'] as String?) ??
    joursDepuis(l['dernier_credit_le'] as String?);

bool _estARelancer(dynamic l, int seuil) => aRelancer(
      solde: l['solde'] as int? ?? 0,
      joursSansPaiement: _joursSansPaiement(l),
      joursDepuisRappel: joursDepuis(l['dernier_rappel_le'] as String?),
      seuil: seuil,
    );

/// « 6 clients à relancer » : touché, la liste ne montre plus qu'eux.
class _BandeauRelance extends StatelessWidget {
  const _BandeauRelance({
    required this.nb,
    required this.montant,
    required this.actif,
    required this.onTap,
  });

  final int nb;
  final int montant;
  final bool actif;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color:
          actif ? rouge.withValues(alpha: 0.14) : rouge.withValues(alpha: 0.06),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.notifications_active_outlined, color: rouge),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('a_relancer').replaceAll('{n}', '$nb'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, color: rouge)),
                    Text(mru(montant), textDirection: TextDirection.ltr),
                  ],
                ),
              ),
              Text(actif ? t('tout_voir') : t('voir'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: rouge)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fin de formule proche, délai de grâce, ou limite Gratuit presque atteinte.
class _BandeauAbonnement extends StatelessWidget {
  const _BandeauAbonnement({
    required this.droits,
    required this.nbClients,
    required this.urgentSeulement,
    required this.onTap,
  });

  final Droits droits;
  final int nbClients;

  /// Vrai quand un autre bandeau est déjà affiché : seules les alertes passent.
  final bool urgentSeulement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = droits;
    final maintenant = DateTime.now();
    final nom = nomFormule(d.formulePayee);
    String? texte;
    var alerte = false;
    final jours = d.joursRestants(maintenant);
    final max = d.formule.maxClients;
    if (d.etat == EtatAbonnement.grace) {
      alerte = true;
      texte = t('bandeau_grace')
          .replaceAll('{formule}', nom)
          .replaceAll('{n}', '${d.joursGrace(maintenant)}');
    } else if (d.etat == EtatAbonnement.actif && jours != null && jours <= 7) {
      texte = t('bandeau_fin_proche')
          .replaceAll('{formule}', nom)
          .replaceAll('{n}', '$jours');
    } else if (max != null && nbClients >= max - 5) {
      alerte = nbClients >= max;
      texte = t('bandeau_limite_proche')
          .replaceAll('{n}', '$nbClients')
          .replaceAll('{max}', '$max');
    }
    if (texte == null || d.lancement || (urgentSeulement && !alerte)) {
      return const SizedBox.shrink();
    }
    final couleur = alerte ? rouge : vert;
    return Material(
      color: couleur.withValues(alpha: 0.08),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(Icons.workspace_premium_outlined, color: couleur),
              const SizedBox(width: 12),
              Expanded(child: Text(texte, style: TextStyle(color: couleur))),
              Icon(Icons.chevron_right, color: couleur),
            ],
          ),
        ),
      ),
    );
  }
}

class _LigneClient extends StatelessWidget {
  const _LigneClient(
      {required this.ligne, required this.seuil, required this.onTap});

  final dynamic ligne;
  final int seuil;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final solde = ligne['solde'] as int? ?? 0;
    final nom = ligne['nom'] as String? ?? '';
    final jours = _joursSansPaiement(ligne);
    final enRetard = solde > 0 && jours != null && jours >= seuil;
    String sousTitre = afficherTelephone(ligne['telephone'] as String?);
    // Isolé de gauche à droite : sinon l'arabe met le « + » à la fin.
    if (sousTitre.isNotEmpty) sousTitre = '\u2066$sousTitre\u2069';
    if (solde > 0 && jours != null) {
      final quand = jours == 0
          ? t('aujourdhui')
          : t('il_y_a_jours').replaceAll('{n}', '$jours');
      sousTitre = sousTitre.isEmpty ? quand : '$sousTitre · $quand';
    }
    return ListTile(
      onTap: onTap,
      minVerticalPadding: 12,
      leading: CircleAvatar(
        backgroundColor: enRetard
            ? rouge.withValues(alpha: 0.12)
            : vert.withValues(alpha: 0.12),
        foregroundColor: enRetard ? rouge : vert,
        child: Text(nom.isEmpty ? '?' : nom.characters.first.toUpperCase()),
      ),
      title: Text(nom,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      subtitle: sousTitre.isEmpty ? null : Text(sousTitre),
      trailing: Text(
        solde > 0 ? mru(solde) : t('solde_nul'),
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: solde > 0 ? (enRetard ? rouge : encre) : Colors.black45,
        ),
      ),
    );
  }
}
