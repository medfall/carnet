import 'dart:async';

import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../apprentissage.dart';
import '../cahier.dart';
import '../dictee.dart';
import '../format.dart';
import '../i18n.dart';
import '../monnaie.dart';
import '../theme.dart';
import 'abonnement_screen.dart';

const _orange = Color(0xFFB45309);

/// « Reprendre mon cahier » : le boutiquier dicte ou tape, client après client,
/// le nom et le total dû. Ce qui est dicté est montré en grand et attend son accord :
/// la dictée peut écrire 3 070 pour 3 270. Il relit la liste, dans l'ordre du cahier,
/// puis enregistre tout d'un coup.
class CahierScreen extends StatefulWidget {
  const CahierScreen({super.key, required this.boutiqueId, required this.estPatron});

  final String boutiqueId;
  final bool estPatron;

  @override
  State<CahierScreen> createState() => _CahierScreenState();
}

class _CahierScreenState extends State<CahierScreen> {
  final _nom = TextEditingController();
  final _montant = TextEditingController();
  final _focusNom = FocusNode();
  final _focusMontant = FocusNode();

  late final StreamSubscription<List<LigneCahier>> _suiviLignes;
  late final StreamSubscription<Map<String, List<ClientConnu>>> _suiviClients;
  late final StreamSubscription<List<NomValide>> _suiviAppris;

  /// Null tant que la base n'a pas répondu.
  List<LigneCahier>? _lignes;
  Map<String, List<ClientConnu>>? _clients;

  /// Langue de la dictée : celle de l'appli, modifiable (chiffres dits en français…).
  String _langueDictee = langue.value;
  bool _ecoute = false;
  String _entendu = '';

  /// Message sous les champs : ligne ajoutée, ou ce qui manque.
  String? _message;
  bool _alerte = false;

  /// Ligne dictée, montrée en grand : elle n'est dans la liste qu'après « C'est bon ».
  ({String nom, int montant})? _dictee;

  /// Montants possibles, si les écritures du téléphone ne disent pas le même.
  List<int> _montants = const [];

  /// Ce qui restait dans les champs quand une autre ligne a été dictée. Remis après.
  ({String nom, String montant, String? entendu})? _pasFinie;

  /// Nom écrit par la dictée, pour la ligne en cours : comparé au nom validé, il
  /// apprend à Carnet comment ce téléphone entend ce boutiquier.
  String? _nomEntendu;
  List<NomValide> _appris = const [];

  /// Noms proposés pour [_dictee], cherchés une seule fois par dictée.
  List<String> _proposes = const [];

  bool _enregistre = false;

  @override
  void initState() {
    super.initState();
    _suiviLignes = suivreCahier(widget.boutiqueId).listen((l) => setState(() => _lignes = l));
    _suiviClients =
        suivreClientsParNom(widget.boutiqueId).listen((c) => setState(() => _clients = c));
    _suiviAppris =
        suivreNomsAppris(widget.boutiqueId).listen((a) => setState(() => _appris = a));
  }

  @override
  void dispose() {
    if (_ecoute) dictee.annuler().ignore();
    _suiviLignes.cancel();
    _suiviClients.cancel();
    _suiviAppris.cancel();
    _nom.dispose();
    _montant.dispose();
    _focusNom.dispose();
    _focusMontant.dispose();
    super.dispose();
  }

  /// Noms à proposer. Un nom tapé ou corrigé à la main n'est pas remis en question.
  /// Les lignes en attente comptent déjà : Carnet apprend dès la ligne suivante.
  List<String> _chercherNoms(String nom) => nom != _nomEntendu
      ? const []
      : Apprentissage([
          ..._appris.reversed,
          for (final l in (_lignes ?? const <LigneCahier>[]).reversed)
            if (l.entendu case final e?) (entendu: e, valide: l.nom),
        ], clients: [
          for (final memeNom in (_clients ?? const <String, List<ClientConnu>>{}).values)
            memeNom.first.nom,
        ]).proposer(nom);

  void _dire(String? message, {bool alerte = false}) => setState(() {
        _message = message;
        _alerte = alerte;
      });

  /// Ajoute la ligne si le nom et le montant sont là. Sinon, dit ce qui manque.
  Future<bool> _ajouter() async {
    final nom = _nom.text.trim();
    final montant = montantSaisi(_montant.text);
    if (nom.isEmpty || montant == null) {
      _dire(
          t(nom.isEmpty
              ? 'dictee_nom_manque'
              : lireMontant(_montant.text) == null
                  ? 'dictee_montant_manque'
                  : 'montant_finit_0'),
          alerte: true);
      return false;
    }
    // Vidés tout de suite : un double appui n'ajoute pas deux fois la ligne.
    _nom.clear();
    _montant.clear();
    final entendu = _nomEntendu;
    _nomEntendu = null;
    await ajouterLigne(widget.boutiqueId, nom, montant, entendu: entendu);
    if (mounted) {
      _dire(t('ligne_ajoutee').replaceAll('{nom}', nom).replaceAll('{montant}', mru(montant)));
    }
    return true;
  }

  /// Au clavier : la ligne est ajoutée et le curseur revient sur le nom.
  Future<void> _ajouterAuClavier() async {
    if (await _ajouter()) {
      if (mounted) _focusNom.requestFocus();
    } else {
      (_nom.text.trim().isEmpty ? _focusNom : _focusMontant).requestFocus();
    }
  }

  Future<void> _dicter() async {
    if (_ecoute) return dictee.terminer();
    FocusScope.of(context).unfocus();
    setState(() {
      _ecoute = true;
      _entendu = '';
      _message = null;
    });
    await dictee.ecouter(
      langue: _langueDictee,
      onTexte: (textes, fini) {
        if (!mounted || textes.isEmpty) return;
        if (fini) {
          _comprendre(textes);
        } else {
          setState(() => _entendu = textes.first);
        }
      },
      // Le nom ou le montant peut déjà être dans les champs, dit juste avant.
      complet: (textes) => textes.map(comprendreDictee).any((l) =>
          (l.nom.isNotEmpty || _nom.text.trim().isNotEmpty) &&
          (l.montant != null || montantSaisi(_montant.text) != null)),
      onFin: (erreur) {
        if (!mounted) return;
        setState(() => _ecoute = false);
        if (erreur != null) _dire(t('dictee_${erreur.name}'), alerte: true);
      },
    );
  }

  /// Remplit les champs avec ce qui a été compris. On peut dire le nom, puis le
  /// montant : ce qui n'est pas redit reste en place.
  void _comprendre(List<String> textes) {
    final lues = textes.map(comprendreDictee);
    // La première écriture avec un nom et un montant, sinon la plus probable.
    final lue = lues.firstWhere((l) => l.nom.isNotEmpty && l.montant != null,
        orElse: () => lues.first);
    if (lue.nom.isEmpty && lue.montant == null) {
      _dire(t('dictee_rien'), alerte: true);
      return;
    }
    final avant =
        (nom: _nom.text.trim(), montant: _montant.text.trim(), entendu: _nomEntendu);
    // Un autre nom que celui commencé : c'est le client suivant. Le premier n'est
    // pas perdu, il revient dans les champs ensuite.
    final suivant = lue.nom.isNotEmpty && avant.nom.isNotEmpty && cleNom(lue.nom) != cleNom(avant.nom);
    final nom = lue.nom.isEmpty ? avant.nom : lue.nom;
    final montant = lue.montant ?? (suivant ? null : montantSaisi(avant.montant));
    if (nom.isNotEmpty && montant != null) {
      _nom.clear();
      _montant.clear();
      setState(() {
        _pasFinie = suivant ? avant : null;
        if (lue.nom.isNotEmpty) _nomEntendu = lue.nom;
        _proposes = _chercherNoms(nom);
        _dictee = (nom: nom, montant: montant);
        _montants = {montant, for (final l in lues) if (l.montant case final m?) m}.take(3).toList();
        _message = null;
      });
    } else if (suivant) {
      // Deux noms sans montant : on garde le premier et on le dit.
      _direPasFinie();
    } else {
      _nom.text = nom;
      if (lue.nom.isNotEmpty) _nomEntendu = lue.nom;
      if (montant != null) _montant.text = '${monnaie.value.depuisMru(montant)}';
      _dire(t(nom.isEmpty ? 'dictee_nom_manque' : 'dictee_montant_manque'), alerte: true);
    }
  }

  void _direPasFinie() {
    final nom = _nom.text.trim();
    _dire(t('ligne_pas_finie').replaceAll('{nom}', nom.isEmpty ? _montant.text.trim() : nom),
        alerte: true);
  }

  void _effacer() {
    _nom.clear();
    _montant.clear();
    _nomEntendu = null;
    _dire(null);
  }

  Future<void> _accepterDictee() async {
    final d = _dictee!;
    final reste = _pasFinie;
    final entendu = _nomEntendu;
    setState(() {
      _dictee = null;
      _pasFinie = null;
      _nomEntendu = reste?.entendu;
    });
    await ajouterLigne(widget.boutiqueId, d.nom, d.montant, entendu: entendu);
    if (!mounted) return;
    if (reste != null) {
      _nom.text = reste.nom;
      _montant.text = reste.montant;
      _direPasFinie();
    } else {
      _dire(t('ligne_ajoutee')
          .replaceAll('{nom}', d.nom)
          .replaceAll('{montant}', mru(d.montant)));
    }
  }

  /// Corrigée au clavier, la ligne dictée va dans la liste.
  Future<void> _corrigerDictee() async {
    final d = await _demanderCorrection(_dictee!);
    if (d == null || !mounted) return;
    setState(() => _dictee = d);
    await _accepterDictee();
  }

  /// Oublie ce qui a été compris et écoute à nouveau.
  Future<void> _redire() {
    _nom.text = _pasFinie?.nom ?? '';
    _montant.text = _pasFinie?.montant ?? '';
    setState(() {
      _nomEntendu = _pasFinie?.entendu;
      _dictee = null;
      _pasFinie = null;
    });
    return _dicter();
  }

  Future<void> _corriger(LigneCahier ligne) async {
    final d = await _demanderCorrection((nom: ligne.nom, montant: ligne.montant));
    if (d != null) await modifierLigne(ligne, d.nom, d.montant);
  }

  Future<({String nom, int montant})?> _demanderCorrection(({String nom, int montant}) ligne) =>
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: _CorrectionLigne(nom: ligne.nom, montant: ligne.montant),
        ),
      );

  Future<void> _choisir(LigneCahier ligne, List<ClientConnu> memeNom) async {
    final choix = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(t('choix_client_titre').replaceAll('{nom}', ligne.nom),
                    style: Theme.of(ctx).textTheme.titleLarge),
              ),
              const SizedBox(height: 8),
              for (final c in memeNom)
                ListTile(
                  leading: const Icon(Icons.person, color: vert),
                  title: Text([
                    t('meme_client'),
                    if (memeNom.length > 1 && (c.telephone ?? '').isNotEmpty)
                      isoler(afficherTelephone(c.telephone)),
                  ].join(' · ')),
                  subtitle: Text(t('meme_client_detail')
                      .replaceAll('{solde}', mru(c.solde))
                      .replaceAll('{total}', mru(c.solde + ligne.montant))),
                  onTap: () => Navigator.pop(ctx, c.id),
                ),
              ListTile(
                leading: const Icon(Icons.person_add_alt_1, color: vert),
                title: Text(t('autre_client')),
                subtitle: Text(t('autre_client_detail')),
                onTap: () => Navigator.pop(ctx, autreClient),
              ),
            ],
          ),
        ),
      ),
    );
    if (choix != null) await choisirClient(ligne.id, choix);
  }

  Future<void> _toutEnregistrer() async {
    // Un client commencé mais pas ajouté serait oublié en quittant l'écran.
    if (_nom.text.trim().isNotEmpty || _montant.text.trim().isNotEmpty) return _direPasFinie();
    final lignes = _lignes!;
    final clients = _clients!;
    // Limite de la formule, comme pour un client ajouté à la main.
    final nouveaux = lignes
        .where((l) => l.clientChoisi(clients[cleNom(l.nom)] ?? const []) == null)
        .length;
    if (nouveaux > 0) {
      final droits = await lireDroits(widget.boutiqueId);
      final nb = await nbClientsActifs(widget.boutiqueId);
      if (!mounted) return;
      if (!droits.peutAjouterClient(nb + nouveaux - 1)) {
        await afficherLimiteAtteinte(
          context,
          message: tn(
            abonnementVisible ? 'limite_clients' : 'limite_clients_simple',
            droits.formule.maxClients!,
          ),
          boutiqueId: widget.boutiqueId,
          estPatron: widget.estPatron,
        );
        return;
      }
    }
    final total = lignes.fold(0, (s, l) => s + l.montant);
    final oui = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tn('cahier_confirmer', lignes.length)
            .replaceAll('{montant}', mru(total))),
        content: Text(t('cahier_confirmer_detail')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('cahier_verifier'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('enregistrer'))),
        ],
      ),
    );
    if (oui != true || !mounted || _enregistre) return;
    setState(() => _enregistre = true);
    final messager = ScaffoldMessenger.of(context);
    try {
      // La plus ancienne d'abord, dans l'ordre du cahier.
      await enregistrerCahier(widget.boutiqueId, lignes.reversed.toList(), clients);
    } catch (e) {
      debugPrint('enregistrerCahier : $e');
      if (!mounted) return;
      setState(() => _enregistre = false);
      _dire(t('cahier_erreur'), alerte: true);
      return;
    }
    if (!mounted) return;
    messager.showSnackBar(
        SnackBar(content: Text(tn('cahier_fini', lignes.length))));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final lignes = _lignes;
    final clients = _clients;
    return PopScope(
      canPop: !_enregistre,
      child: Scaffold(
        appBar: AppBar(title: Text(t('cahier'))),
        body: lignes == null || clients == null || _enregistre
            ? const Center(child: CircularProgressIndicator())
            : SafeArea(child: _contenu(lignes, clients)),
      ),
    );
  }

  Widget _contenu(List<LigneCahier> lignes, Map<String, List<ClientConnu>> clients) {
    final parNom = <String, int>{};
    var aChoisir = 0;
    var total = 0;
    for (final l in lignes) {
      final cle = cleNom(l.nom);
      parNom[cle] = (parNom[cle] ?? 0) + 1;
      if (l.aChoisir(clients[cle] ?? const [])) aChoisir++;
      total += l.montant;
    }
    final clavier = MediaQuery.of(context).viewInsets.bottom > 0;
    return Column(
      children: [
        // Toujours visible, pour comparer avec le total du cahier.
        if (lignes.isNotEmpty)
          Container(
            width: double.infinity,
            color: vert.withValues(alpha: 0.10),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
                tn('cahier_total', lignes.length)
                    .replaceAll('{montant}', mru(total)),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: vert)),
          ),
        Expanded(
          // Dans l'ordre du cahier : la saisie est en bas, après la dernière ligne, et
          // la liste (la plus récente d'abord) remonte à partir d'elle.
          child: Align(
            alignment: Alignment.topCenter,
            child: ListView.separated(
              reverse: true,
              shrinkWrap: true,
              itemCount: lignes.length + 1,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                if (i == 0) return _saisie(lignes.isEmpty);
                final l = lignes[i - 1];
                final cle = cleNom(l.nom);
                final memeNom = clients[cle] ?? const <ClientConnu>[];
                return _Ligne(
                  key: ValueKey(l.id),
                  ligne: l,
                  memeNom: memeNom,
                  enDouble: parNom[cle]! > 1,
                  onChoisir: () => _choisir(l, memeNom),
                  onCorriger: () => _corriger(l),
                  onRetirer: () => retirerLigne(l.id),
                );
              },
            ),
          ),
        ),
        // Caché pendant la frappe : la place est comptée sur un petit écran.
        if (lignes.isNotEmpty && !clavier)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (aChoisir > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(tn('cahier_reste_choix', aChoisir),
                        textAlign: TextAlign.center, style: const TextStyle(color: _orange)),
                  ),
                FilledButton(
                  onPressed: aChoisir > 0 || _ecoute || _dictee != null ? null : _toutEnregistrer,
                  child: Text(tn('cahier_valider', lignes.length)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _saisie(bool premiere) {
    if (_dictee case final d?) {
      return _LigneDictee(
        nom: d.nom,
        montant: d.montant,
        montants: _montants,
        proposes: _proposes,
        onMontantChoisi: (montant) => setState(() {
          _dictee = (nom: d.nom, montant: montant);
          _montants = const [];
        }),
        onNomChoisi: (nom) {
          _dictee = (nom: nom, montant: d.montant);
          _accepterDictee();
        },
        onBon: _accepterDictee,
        onCorriger: _corrigerDictee,
        onRedire: _redire,
      );
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (premiere) ...[
            Text(t('cahier_intro'), style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(t('cahier_garde')),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: _ecoute ? rouge : vert),
                  onPressed: _dicter,
                  icon: Icon(_ecoute ? Icons.stop : Icons.mic),
                  label: Text(t(_ecoute ? 'dictee_ecoute' : 'dicter')),
                ),
              ),
              const SizedBox(width: 12),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'ar', label: Text('عربي')),
                  ButtonSegment(value: 'fr', label: Text('FR')),
                ],
                selected: {_langueDictee},
                onSelectionChanged:
                    _ecoute ? null : (s) => setState(() => _langueDictee = s.first),
              ),
            ],
          ),
          if (_ecoute && _entendu.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_entendu, style: const TextStyle(fontStyle: FontStyle.italic)),
            ),
          const SizedBox(height: 12),
          _ChampsLigne(
            nom: _nom,
            montant: _montant,
            focusNom: _focusNom,
            focusMontant: _focusMontant,
            onFini: _ajouterAuClavier,
          ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(_message!, style: TextStyle(color: _alerte ? _orange : vert)),
                  ),
                  if (_alerte && (_nom.text.isNotEmpty || _montant.text.isNotEmpty))
                    TextButton(onPressed: _effacer, child: Text(t('effacer'))),
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _ecoute ? null : _ajouterAuClavier,
            icon: const Icon(Icons.add),
            label: Text(t('ajouter_ligne')),
          ),
        ],
      ),
    );
  }
}

/// Ce que la dictée a compris, en grand, à comparer avec le cahier.
class _LigneDictee extends StatelessWidget {
  const _LigneDictee({
    required this.nom,
    required this.montant,
    required this.montants,
    required this.proposes,
    required this.onMontantChoisi,
    required this.onNomChoisi,
    required this.onBon,
    required this.onCorriger,
    required this.onRedire,
  });

  final String nom;
  final int montant;
  final List<int> montants;
  final List<String> proposes;
  final ValueChanged<int> onMontantChoisi;
  final ValueChanged<String> onNomChoisi;
  final VoidCallback onBon;
  final VoidCallback onCorriger;
  final VoidCallback onRedire;

  @override
  Widget build(BuildContext context) {
    // Le montant d'abord : une dette fausse est plus grave qu'un nom mal écrit.
    final doute = montants.length > 1;
    final proposes = doute ? const <String>[] : this.proposes;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(t('comparez'), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(nom,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          if (doute) ...[
            const SizedBox(height: 12),
            Text(t('quel_montant'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            for (final m in montants)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: () => onMontantChoisi(m),
                  child: Text(mru(m),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
                ),
              ),
          ] else
            // Réduit plutôt que coupé : un montant doit toujours se lire en entier.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(mru(montant),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: vert)),
            ),
          const SizedBox(height: 12),
          if (proposes.isEmpty && !doute)
            FilledButton.icon(
              onPressed: onBon,
              icon: const Icon(Icons.check),
              label: Text(t('cest_bon')),
            ),
          // Le nom semble mal entendu : pas de « C'est bon », on touche le bon nom.
          // Un bouton à côté de « C'est bon » passait inaperçu.
          if (proposes.isNotEmpty) ...[
            Text(t('quel_nom'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            for (final choix in [...proposes, nom])
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton(
                  onPressed: () => onNomChoisi(choix),
                  child: Text(choix,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onCorriger,
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(t('corriger')),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRedire,
                  icon: const Icon(Icons.mic),
                  label: Text(t('redire')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Nom et total dû, côte à côte.
class _ChampsLigne extends StatelessWidget {
  const _ChampsLigne({
    required this.nom,
    required this.montant,
    required this.onFini,
    this.focusNom,
    this.focusMontant,
  });

  final TextEditingController nom;
  final TextEditingController montant;
  final FocusNode? focusNom;
  final FocusNode? focusMontant;
  final VoidCallback onFini;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 3,
          child: TextField(
            controller: nom,
            focusNode: focusNom,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(labelText: t('nom')),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: TextField(
            controller: montant,
            focusNode: focusMontant,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: t('total_client')),
            // Garde le clavier ouvert : onFini place le curseur.
            onEditingComplete: onFini,
          ),
        ),
      ],
    );
  }
}

class _Ligne extends StatelessWidget {
  const _Ligne({
    super.key,
    required this.ligne,
    required this.memeNom,
    required this.enDouble,
    required this.onChoisir,
    required this.onCorriger,
    required this.onRetirer,
  });

  final LigneCahier ligne;
  final List<ClientConnu> memeNom;
  final bool enDouble;
  final VoidCallback onChoisir;
  final VoidCallback onCorriger;
  final VoidCallback onRetirer;

  @override
  Widget build(BuildContext context) {
    final aChoisir = ligne.aChoisir(memeNom);
    final existant = ligne.clientChoisi(memeNom);
    final infos = [
      if (aChoisir)
        t('deja_dans_carnet')
      else if (existant != null)
        t('ajoute_a_existant').replaceAll('{total}', mru(existant.solde + ligne.montant))
      else if (memeNom.isNotEmpty)
        t('nouveau_meme_nom'),
      if (enDouble) t('ligne_en_double'),
    ];
    final alerte = aChoisir || enDouble;
    return ListTile(
      tileColor: alerte ? _orange.withValues(alpha: 0.08) : null,
      onTap: onCorriger,
      title: Text(ligne.nom, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
      subtitle: infos.isEmpty
          ? null
          : InkWell(
              onTap: memeNom.isEmpty ? null : onChoisir,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(infos.join('\n'),
                    style: TextStyle(color: alerte ? _orange : Colors.black54)),
              ),
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(mru(ligne.montant),
              textDirection: TextDirection.ltr,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          IconButton(
            onPressed: onRetirer,
            tooltip: t('retirer'),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}

/// Correction d'une ligne, dictée ou déjà dans la liste. Rend le nom et le montant corrigés.
class _CorrectionLigne extends StatefulWidget {
  const _CorrectionLigne({required this.nom, required this.montant});

  final String nom;
  final int montant;

  @override
  State<_CorrectionLigne> createState() => _CorrectionLigneState();
}

class _CorrectionLigneState extends State<_CorrectionLigne> {
  bool _pasRond = false;
  late final _nom = TextEditingController(text: widget.nom);
  late final _montant = TextEditingController(text: '${monnaie.value.depuisMru(widget.montant)}');

  @override
  void dispose() {
    _nom.dispose();
    _montant.dispose();
    super.dispose();
  }

  void _enregistrer() {
    final nom = _nom.text.trim();
    final montant = montantSaisi(_montant.text);
    if (nom.isEmpty || montant == null) {
      return setState(() => _pasRond = montant == null && lireMontant(_montant.text) != null);
    }
    Navigator.of(context).pop((nom: nom, montant: montant));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t('modifier_ligne'), style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            _ChampsLigne(nom: _nom, montant: _montant, onFini: _enregistrer),
            if (_pasRond)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(t('montant_finit_0'), style: const TextStyle(color: _orange)),
              ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _enregistrer, child: Text(t('enregistrer'))),
          ],
        ),
      ),
    );
  }
}
