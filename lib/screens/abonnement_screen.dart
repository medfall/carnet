import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../db/database.dart';
import '../i18n.dart';
import '../theme.dart';

/// Nom de la formule dans la langue courante.
String nomFormule(String id) => t('formule_$id');

/// "2027-01-09T…" -> "09/01/2027"
String dateJour(DateTime? d) {
  if (d == null) return '';
  final l = d.toLocal();
  String deux(int v) => v.toString().padLeft(2, '0');
  return '${deux(l.day)}/${deux(l.month)}/${l.year}';
}

/// Fenêtre « Limite atteinte », avec un bouton vers Mon abonnement.
Future<void> afficherLimiteAtteinte(
  BuildContext context, {
  required String message,
  required String boutiqueId,
  required bool estPatron,
}) async {
  final voir = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('limite_titre')),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('fermer'))),
        if (abonnementVisible)
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(t('voir_abonnement'))),
      ],
    ),
  );
  if (voir == true && context.mounted) {
    ouvrirAbonnement(context, boutiqueId: boutiqueId, estPatron: estPatron);
  }
}

void ouvrirAbonnement(BuildContext context, {required String boutiqueId, required bool estPatron}) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => AbonnementScreen(boutiqueId: boutiqueId, estPatron: estPatron),
  ));
}

/// Écran « Mon abonnement » : formule en cours, utilisation, formules, saisie d'un code.
/// Volontairement sans prix ni moyen de paiement (règles Google Play) :
/// les codes se vendent hors de l'appli.
class AbonnementScreen extends StatefulWidget {
  const AbonnementScreen({super.key, required this.boutiqueId, required this.estPatron});

  final String boutiqueId;
  final bool estPatron;

  @override
  State<AbonnementScreen> createState() => _AbonnementScreenState();
}

class _AbonnementScreenState extends State<AbonnementScreen> {
  late final Stream<Droits> _droits = suivreDroits(widget.boutiqueId);
  late final Stream _compteurs = db.watch(
    'SELECT '
    '(SELECT COUNT(*) FROM clients WHERE boutique_id = ?1 AND archive = 0) AS clients, '
    '(SELECT COUNT(*) FROM membres WHERE boutique_id = ?1 AND actif = 1) AS telephones',
    parameters: [widget.boutiqueId],
  );

  Future<void> _saisirCode() async {
    final saisie = TextEditingController();
    String? erreur;
    var envoi = false;
    final resultat = await showDialog<ResultatCode>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(t('code_activation')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: saisie,
                autofocus: true,
                textDirection: TextDirection.ltr,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(fontSize: 20, letterSpacing: 2),
                decoration: InputDecoration(hintText: 'XXXXX-XXXXX', errorText: erreur),
              ),
              const SizedBox(height: 8),
              Text(t('code_info'), style: Theme.of(ctx).textTheme.bodySmall),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('annuler'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              onPressed: envoi
                  ? null
                  : () async {
                      if (normaliserCode(saisie.text).length < 6) {
                        setLocal(() => erreur = t('code_invalide'));
                        return;
                      }
                      setLocal(() {
                        envoi = true;
                        erreur = null;
                      });
                      final r = await activerCode(widget.boutiqueId, saisie.text);
                      if (!ctx.mounted) return;
                      if (r.ok) {
                        Navigator.pop(ctx, r);
                      } else {
                        setLocal(() {
                          envoi = false;
                          erreur = _messageErreur(r.raison);
                        });
                      }
                    },
              child: envoi
                  ? const SizedBox(
                      width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(t('activer')),
            ),
          ],
        ),
      ),
    );
    if (resultat == null || !mounted) return;
    final message = resultat.type == 'sms'
        ? tn('code_ok_sms', resultat.smsAjoutes ?? 0)
        : t('code_ok_formule')
            .replaceAll('{formule}', nomFormule(resultat.formule ?? 'pro'))
            .replaceAll('{date}', dateJour(resultat.expireLe));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.check_circle, color: vert, size: 48),
        content: Text(message, textAlign: TextAlign.center),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t('fermer')))],
      ),
    );
  }

  static String _messageErreur(String? raison) => switch (raison) {
        'deja_utilise' => t('code_deja_utilise'),
        'trop_essais' => t('code_trop_essais'),
        'reserve_patron' => t('seul_patron_code'),
        'code_invalide' => t('code_invalide'),
        _ => t('code_reseau'),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('abonnement'))),
      body: StreamBuilder<Droits>(
        stream: _droits,
        builder: (context, snap) {
          final d = snap.data;
          if (d == null) return const Center(child: CircularProgressIndicator());
          // Autour de la liste, pas dedans : une liste recrée ses éléments au
          // défilement, et ce flux ne peut être écouté qu'une fois.
          return StreamBuilder(
            stream: _compteurs,
            builder: (context, s) {
              final l = (s.data as List?)?.firstOrNull;
              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _CarteFormule(droits: d),
                  const SizedBox(height: 16),
                  _Utilisation(
                    droits: d,
                    clients: l?['clients'] as int? ?? 0,
                    telephones: l?['telephones'] as int? ?? 0,
                  ),
                  const SizedBox(height: 24),
                  Text(t('les_formules'), style: Theme.of(context).textTheme.titleMedium),
                  if (d.lancement) Text(t('lancement_apres')),
                  const SizedBox(height: 8),
                  for (final f in d.formules)
                    _CarteOffre(formule: f, actuelle: !d.lancement && f.id == d.formule.id),
                  const SizedBox(height: 16),
                  Text(t('comment_passer')),
                  const SizedBox(height: 16),
                  if (widget.estPatron)
                    FilledButton.icon(
                      onPressed: _saisirCode,
                      icon: const Icon(Icons.vpn_key),
                      label: Text(t('j_ai_un_code')),
                    )
                  else
                    Text(t('seul_patron_code'), style: const TextStyle(color: Colors.black54)),
                  const SizedBox(height: 32),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _CarteFormule extends StatelessWidget {
  const _CarteFormule({required this.droits});

  final Droits droits;

  @override
  Widget build(BuildContext context) {
    final d = droits;
    final maintenant = DateTime.now();
    if (d.lancement) {
      return Card(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('formule_actuelle'), style: const TextStyle(color: Colors.black54)),
              Text(t('lancement'),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: vert)),
              const SizedBox(height: 4),
              Text(tn('lancement_info', d.formule.maxTelephones)),
              if (d.finLancement != null)
                Text(t('lancement_jusqu').replaceAll('{date}', dateJour(d.finLancement)),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }
    final String detail;
    Color couleur = vert;
    switch (d.etat) {
      case EtatAbonnement.gratuit:
        detail = t('sans_fin');
      case EtatAbonnement.actif:
        detail = d.expireLe == null
            ? t('sans_fin')
            : t('valable_jusqu').replaceAll('{date}', dateJour(d.expireLe));
      case EtatAbonnement.grace:
        couleur = rouge;
        detail = tn('formule_grace', d.joursGrace(maintenant))
            .replaceAll('{date}', dateJour(d.expireLe));
      case EtatAbonnement.expire:
        couleur = rouge;
        detail = t('formule_expiree')
            .replaceAll('{formule}', nomFormule(d.formulePayee))
            .replaceAll('{date}', dateJour(d.expireLe));
    }
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('formule_actuelle'), style: const TextStyle(color: Colors.black54)),
            Text(nomFormule(d.formule.id),
                style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: vert)),
            const SizedBox(height: 4),
            Text(detail, style: TextStyle(color: couleur)),
          ],
        ),
      ),
    );
  }
}

class _Utilisation extends StatelessWidget {
  const _Utilisation({required this.droits, required this.clients, required this.telephones});

  final Droits droits;
  final int clients;
  final int telephones;

  @override
  Widget build(BuildContext context) {
    final f = droits.formule;
    final maxC = f.maxClients;
    Widget ligne(String libelle, String valeur, {bool alerte = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Expanded(child: Text(libelle)),
              Text(valeur,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontWeight: FontWeight.w700, color: alerte ? rouge : encre)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('utilisation'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        ligne(t('clients_utilises'), maxC == null ? '$clients (${t('illimite')})' : '$clients / $maxC',
            alerte: maxC != null && clients >= maxC),
        ligne(t('telephones_utilises'), '$telephones / ${f.maxTelephones}',
            alerte: telephones > f.maxTelephones),
        if (droits.smsRestants > 0) ligne(t('sms_restants'), '${droits.smsRestants}'),
      ],
    );
  }
}

class _CarteOffre extends StatelessWidget {
  const _CarteOffre({required this.formule, required this.actuelle});

  final Formule formule;
  final bool actuelle;

  @override
  Widget build(BuildContext context) {
    final f = formule;
    final points = <String>[
      f.maxClients == null
          ? t('f_clients_illimites')
          : tn('f_clients_max', f.maxClients!),
      f.maxTelephones == 1
          ? t('f_telephones_1')
          : tn('f_telephones_n', f.maxTelephones)
              .replaceAll('{m}', '${f.maxTelephones - 1}'),
      t('f_sauvegarde'),
      t('f_rappels_manuels'),
      if (f.rappelsAutoMois > 0) tn('f_rappels_auto', f.rappelsAutoMois),
      if (f.exportPdf) t('f_pdf'),
      if (f.multiBoutiques) t('f_multi'),
    ];
    return Card(
      color: actuelle ? vert.withValues(alpha: 0.08) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: actuelle ? vert : Colors.black12, width: actuelle ? 2 : 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(nomFormule(f.id),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
                if (actuelle) const Icon(Icons.check_circle, color: vert),
              ],
            ),
            const SizedBox(height: 8),
            for (final p in points)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(Icons.check, size: 16, color: vert),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(p)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
