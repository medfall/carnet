import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/database.dart';
import '../db/requetes.dart';
import '../format.dart';
import '../historique.dart';
import '../i18n.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets/entree_menu.dart';
import '../widgets/historique_operations.dart';
import '../widgets/operation_notee.dart';
import '../widgets/regler_credits.dart';
import 'client_form.dart';
import 'operation_screen.dart';

/// Fiche client : solde, actions et historique.
class ClientScreen extends StatefulWidget {
  const ClientScreen({
    super.key,
    required this.clientId,
    required this.boutiqueId,
    required this.boutiqueNom,
    required this.estPatron,
  });

  final String clientId;
  final String boutiqueId;
  final String boutiqueNom;
  final bool estPatron;

  @override
  State<ClientScreen> createState() => _ClientScreenState();
}

class _ClientScreenState extends State<ClientScreen> {
  late final Stream _client =
      db.watch('SELECT * FROM clients WHERE id = ?', parameters: [widget.clientId]);
  late final StreamSubscription _solde;
  late final StreamSubscription _historique;

  int _soldeActuel = 0;
  List<LigneSuivie> _lignes = const [];
  final _coches = <String>{};

  /// Vrai : la fiche ne montre que les crédits à régler, avec une case devant chacun.
  bool _choix = false;

  void _choisirCredits(bool choix) => setState(() {
        _choix = choix;
        _coches.clear();
      });

  @override
  void initState() {
    super.initState();
    _solde = db.watch(sqlSoldeClient, parameters: [widget.clientId]).listen((l) {
      setState(() => _soldeActuel = l.isEmpty ? 0 : (l.first['solde'] as int? ?? 0));
    });
    _historique = db.watch(sqlHistorique, parameters: [widget.clientId]).listen((ops) {
      setState(() => _lignes = suivreCredits([for (final op in ops) _ligne(op)]));
    });
  }

  @override
  void dispose() {
    _solde.cancel();
    _historique.cancel();
    super.dispose();
  }

  static LigneDette _ligne(Map op) => LigneDette(
        id: op['id'] as String,
        type: op['type'] as String? ?? '',
        typeAnnule: op['type_annule'] as String?,
        annulee: op['est_annulee'] == 1,
        montant: op['montant_mru'] as int? ?? 0,
        description: op['description'] as String?,
        moyen: op['moyen'] as String?,
        saisiLe: op['saisi_le'] as String? ?? '',
        regleId: op['regle_operation_id'] as String?,
        par: op['saisi_par_nom'] as String? ?? afficherTelephone(op['saisi_par_tel'] as String?),
      );

  Future<void> _saisir(String type, Map client) async {
    final messager = ScaffoldMessenger.of(context);
    // Le message de l'opération d'avant cacherait le bouton du pavé.
    messager.clearSnackBars();
    final notee = await Navigator.of(context).push<OperationNotee>(MaterialPageRoute(
      builder: (_) => OperationScreen(
        type: type,
        boutiqueId: widget.boutiqueId,
        clientId: widget.clientId,
        clientNom: client['nom'] as String? ?? '',
        soldeActuel: _soldeActuel,
        plafond: client['plafond_credit_mru'] as int?,
        // Avec un seul crédit, « Tout payé » suffit.
        onChoisirCredits: type == 'paiement' && _lignes.where((l) => l.aRegler).length > 1
            ? () => _choisirCredits(true)
            : null,
      ),
    ));
    if (notee == null || !messager.mounted) return;
    final nom = client['nom'] as String? ?? '';
    final tel = client['telephone'] as String? ?? '';
    final aPrevenir = type == 'credit' && tel.isNotEmpty;
    annoncerOperation(
      messager,
      type: type,
      montant: notee.montant,
      clientNom: nom,
      onAnnuler: _annulationRapide([(id: notee.id, montant: notee.montant)]),
      etatNotif: !aPrevenir
          ? null
          : () async {
              final etat = await notifClient(widget.clientId);
              // Le serveur n'annonce pas un crédit daté de plus de 7 jours (migration 0008).
              final ancien = (joursDepuis(notee.saisiLe) ?? 0) >= 6;
              return ancien && etat == NotifClient.prevenu ? NotifClient.inconnu : etat;
            },
      onWhatsapp: !aPrevenir
          ? null
          : () => _ouvrirWhatsapp(
                tel,
                messageCredit(
                  langueMessage: langue.value,
                  client: nom,
                  boutique: widget.boutiqueNom,
                  montant: deuxMonnaies(notee.montant),
                  date: dateNotee(notee.saisiLe),
                  description: notee.description,
                ),
              ),
    );
  }

  /// « Annuler » du message affiché après la saisie : sans autre question, et aussi
  /// après avoir quitté la fiche. Null pour un assistant : le serveur refuserait.
  Future<void> Function()? _annulationRapide(List<({String id, int montant})> operations) {
    if (!widget.estPatron) return null;
    final (boutiqueId, clientId) = (widget.boutiqueId, widget.clientId);
    return () => annulerOperations(operations, boutiqueId: boutiqueId, clientId: clientId);
  }

  /// Ouvre WhatsApp avec le message prêt. Faux si c'est impossible.
  Future<bool> _ouvrirWhatsapp(String tel, String texte) async {
    final url = Uri.parse('https://wa.me/$tel?text=${Uri.encodeComponent(texte)}');
    final ouvert = await launchUrl(url, mode: LaunchMode.externalApplication);
    if (!ouvert && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('whatsapp_impossible'))));
    }
    return ouvert;
  }

  /// Envoie le rappel dans la langue de l'appli, sauf si [autreLangue] est demandé.
  Future<void> _rappel(Map client, {bool autreLangue = false}) async {
    final tel = client['telephone'] as String?;
    if (tel == null || tel.isEmpty) {
      // Le message reste affiché si on quitte la fiche : son bouton doit marcher
      // aussi depuis l'écran d'avant, quand le contexte de la fiche n'existe plus.
      final navigateur = Navigator.of(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        persist: false,
        duration: const Duration(seconds: 10),
        content: Text(t('pas_de_telephone')),
        action: SnackBarAction(
          label: t('ajouter_numero'),
          onPressed: () {
            if (navigateur.mounted) _modifier(client, navigateur.context);
          },
        ),
      ));
      return;
    }
    final autre = langue.value == 'ar' ? 'fr' : 'ar';
    final langueMessage = autreLangue ? autre : langue.value;
    final texte = messageRappel(
      langueMessage: langueMessage,
      client: client['nom'] as String? ?? '',
      boutique: widget.boutiqueNom,
      montant: deuxMonnaies(_soldeActuel),
    );
    if (!await _ouvrirWhatsapp(tel, texte)) return;
    await db.execute(
      'INSERT INTO rappels (id, boutique_id, client_id, canal, langue, montant_du_mru, envoye_le, cree_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        nouvelId(),
        widget.boutiqueId,
        widget.clientId,
        'whatsapp',
        langueMessage,
        _soldeActuel,
        maintenant(),
        maintenant(),
      ],
    );
  }

  void _cocher(LigneSuivie l) => setState(() {
        if (!_coches.remove(l.ligne.id)) _coches.add(l.ligne.id);
      });

  /// Crédits cochés et toujours à régler (un assistant a pu en régler un entre-temps).
  List<LigneSuivie> get _choisis =>
      [for (final l in _lignes) if (l.aRegler && _coches.contains(l.ligne.id)) l];

  /// Un paiement par crédit coché, du montant qu'il restait à payer dessus.
  Future<void> _regler(String clientNom) async {
    // Montants figés ici : ce sont ceux que le boutiquier voit et encaisse.
    final credits = [
      for (final l in _choisis) (id: nouvelId(), regle: l.ligne.id, montant: l.reste),
    ];
    if (credits.isEmpty) return;
    final messager = ScaffoldMessenger.of(context);
    final r = await demanderReglement(
      context,
      nombre: credits.length,
      total: credits.fold(0, (s, c) => s + c.montant),
    );
    if (r == null) return;
    await db.writeTransaction((tx) async {
      for (final c in credits) {
        await tx.execute(
          'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, moyen, saisi_par, saisi_le, regle_operation_id) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
          [
            c.id,
            widget.boutiqueId,
            widget.clientId,
            'paiement',
            c.montant,
            r.moyen,
            utilisateurId,
            r.saisiLe,
            c.regle,
          ],
        );
      }
    });
    if (mounted) _choisirCredits(false);
    if (!messager.mounted) return;
    annoncerOperation(
      messager,
      type: 'paiement',
      montant: credits.fold(0, (s, c) => s + c.montant),
      clientNom: clientNom,
      onAnnuler: _annulationRapide([for (final c in credits) (id: c.id, montant: c.montant)]),
    );
  }

  /// Annule l'opération. Pour un crédit réglé en le cochant, annule d'abord ce
  /// paiement : le crédit redevient à régler, et peut alors être annulé à son tour.
  Future<void> _annuler(LigneSuivie suivie) async {
    if (!widget.estPatron) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('seul_patron_annule'))));
      return;
    }
    final reglement = suivie.reglements.isNotEmpty;
    final ops = reglement ? List.of(suivie.reglements) : [suivie.ligne];
    final montant = ops.fold(0, (s, o) => s + o.montant);
    final cle = reglement ? 'annuler_reglement' : 'annuler_operation';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(cle)),
        content: Text('${t(ops.first.type)} · ${isoler(mru(montant))}\n\n${t('${cle}_detail')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('garder'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('confirmer_annulation'), style: const TextStyle(color: rouge)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await annulerOperations(
      [for (final op in ops) (id: op.id, montant: op.montant)],
      boutiqueId: widget.boutiqueId,
      clientId: widget.clientId,
    );
  }

  Future<void> _modifier(Map client, BuildContext context) async {
    await afficherFormulaireClient(
      context,
      boutiqueId: widget.boutiqueId,
      clientId: widget.clientId,
      nom: client['nom'] as String?,
      telephone: client['telephone'] as String?,
      plafond: client['plafond_credit_mru'] as int?,
    );
  }

  /// Archiver cache le client de la liste : interdit tant que son solde n'est pas à zéro,
  /// sinon sa dette disparaîtrait du total dû. Le serveur fait la même vérification.
  Future<void> _archiver(Map client) async {
    final r = await db.get(sqlSoldeClient, [widget.clientId]);
    final solde = r['solde'] as int? ?? 0;
    if (!mounted) return;
    if (solde != 0) {
      final cle = solde > 0 ? 'archiver_solde_du' : 'archiver_solde_negatif';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t(cle).replaceAll('{montant}', mru(solde.abs()))),
      ));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('archiver_titre').replaceAll('{nom}', client['nom'] as String? ?? '')),
        content: Text(t('archiver_detail')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('annuler'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('archiver'))),
        ],
      ),
    );
    if (ok != true) return;
    await db.execute(
      'UPDATE clients SET archive = 1, modifie_le = ? WHERE id = ?',
      [maintenant(), widget.clientId],
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: _client,
      builder: (context, snapClient) {
        final lignes = (snapClient.data as List?) ?? const [];
        if (lignes.isEmpty) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final Map client = Map.of(lignes.first as Map);
        if (_choix) return _ecranChoix(client);
        return Scaffold(
          appBar: AppBar(
            title: Text(client['nom'] as String? ?? ''),
            actions: [
              IconButton(
                tooltip: t('modifier_client'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _modifier(client, context),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'archiver') _archiver(client);
                },
                itemBuilder: (_) => [
                  entreeMenu('archiver', Icons.archive_outlined, t('archiver')),
                ],
              ),
            ],
          ),
          body: HistoriqueOperations(
            lignes: _lignes,
            entete: _entete(client),
            onAnnuler: _annuler,
          ),
        );
      },
    );
  }

  /// Ouvert par Paiement › « Choisir les crédits payés ». Retour revient à la fiche.
  Widget _ecranChoix(Map client) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (ferme, _) {
          if (!ferme) _choisirCredits(false);
        },
        child: Scaffold(
          appBar: AppBar(
            leading: CloseButton(onPressed: () => _choisirCredits(false)),
            title: Text('${t('paiement')} · ${client['nom'] as String? ?? ''}'),
          ),
          body: HistoriqueOperations(lignes: _lignes, coches: _coches, onCocher: _cocher),
          bottomNavigationBar: _barreReglement(client['nom'] as String? ?? ''),
        ),
      );

  List<Widget> _entete(Map client) {
    final tel = afficherTelephone(client['telephone'] as String?);
    return [
      Container(
        width: double.infinity,
        color: vert,
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tel.isNotEmpty)
              Text(tel,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(color: Colors.white, fontSize: 16)),
            const SizedBox(height: 8),
            Text(t('solde'), style: const TextStyle(color: Colors.white, fontSize: 16)),
            Text(mru(_soldeActuel),
                textDirection: TextDirection.ltr,
                style: const TextStyle(
                    color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: rouge),
                onPressed: () => _saisir('credit', client),
                icon: const Icon(Icons.add),
                label: Text(t('credit')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _saisir('paiement', client),
                icon: const Icon(Icons.payments_outlined),
                label: Text(t('paiement')),
              ),
            ),
          ],
        ),
      ),
      // Rien à rappeler à un client qui ne doit rien.
      if (_soldeActuel > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => _rappel(client),
                icon: const Icon(Icons.send_outlined),
                label: Text(t('rappel_whatsapp')),
              ),
              // Rare : le client lit l'autre langue. Le nom de la langue seul faisait
              // croire que le bouton changeait la langue de l'appli.
              TextButton(
                onPressed: () => _rappel(client, autreLangue: true),
                child: Text(t('rappel_autre_langue'), style: const TextStyle(fontSize: 16)),
              ),
            ],
          ),
        ),
    ];
  }

  /// Total des crédits cochés, avec le bouton pour les marquer comme payés.
  Widget? _barreReglement(String clientNom) {
    final choisis = _choisis;
    if (choisis.isEmpty) return null;
    final total = choisis.fold(0, (s, l) => s + l.reste);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: FilledButton.icon(
          onPressed: () => _regler(clientNom),
          icon: const Icon(Icons.done_all),
          label: Text(t('regler_coches').replaceAll('{montant}', mru(total))),
        ),
      ),
    );
  }
}
