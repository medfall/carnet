import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../db/database.dart';
import '../db/requetes.dart';
import '../format.dart';
import '../i18n.dart';
import '../push.dart';
import '../theme.dart';
import '../widgets/prevenir_client.dart';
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
  late final Stream _solde = db.watch(sqlSoldeClient, parameters: [widget.clientId]);
  late final Stream _historique = db.watch(sqlHistorique, parameters: [widget.clientId]);

  int _soldeActuel = 0;

  Future<void> _saisir(String type, Map client) async {
    final credit = await Navigator.of(context).push<CreditNote>(MaterialPageRoute(
      builder: (_) => OperationScreen(
        type: type,
        boutiqueId: widget.boutiqueId,
        clientId: widget.clientId,
        clientNom: client['nom'] as String? ?? '',
        soldeActuel: _soldeActuel,
        plafond: client['plafond_credit_mru'] as int?,
      ),
    ));
    final tel = client['telephone'] as String?;
    if (credit == null || tel == null || tel.isEmpty || !mounted) return;
    await proposerDePrevenir(
      ScaffoldMessenger.of(context),
      credit: credit,
      clientNom: client['nom'] as String? ?? '',
      boutiqueNom: widget.boutiqueNom,
      auraNotification: () => clientAuraNotification(widget.clientId),
      ouvrirWhatsapp: (texte) => _ouvrirWhatsapp(tel, texte),
    );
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(t('pas_de_telephone')),
        action: SnackBarAction(label: t('ajouter_numero'), onPressed: () => _modifier(client)),
      ));
      return;
    }
    final autre = langue.value == 'ar' ? 'fr' : 'ar';
    final langueMessage = autreLangue ? autre : langue.value;
    final texte = messageRappel(
      langueMessage: langueMessage,
      client: client['nom'] as String? ?? '',
      boutique: widget.boutiqueNom,
      montant: mru(_soldeActuel),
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

  Future<void> _annuler(Map op) async {
    if (!widget.estPatron) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('seul_patron_annule'))));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('annuler_operation')),
        content: Text(
            '${t(op['type'] as String)} · ${mru(op['montant_mru'] as int? ?? 0)}\n\n${t('annuler_operation_detail')}'),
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
    await db.execute(
      'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, saisi_par, saisi_le, annule_operation_id) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        nouvelId(),
        widget.boutiqueId,
        widget.clientId,
        'annulation',
        op['montant_mru'],
        utilisateurId,
        maintenant(),
        op['id'],
      ],
    );
  }

  Future<void> _modifier(Map client) async {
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
        return Scaffold(
          appBar: AppBar(
            title: Text(client['nom'] as String? ?? ''),
            actions: [
              IconButton(
                tooltip: t('modifier_client'),
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _modifier(client),
              ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  if (v == 'archiver') _archiver(client);
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'archiver', child: Text(t('archiver'))),
                ],
              ),
            ],
          ),
          body: Column(
            children: [
              StreamBuilder(
                stream: _solde,
                builder: (context, snap) {
                  final l = (snap.data as List?) ?? const [];
                  _soldeActuel = l.isEmpty ? 0 : (l.first['solde'] as int? ?? 0);
                  final tel = afficherTelephone(client['telephone'] as String?);
                  return Container(
                    width: double.infinity,
                    color: vert,
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (tel.isNotEmpty)
                          Text(tel,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(color: Colors.white70)),
                        const SizedBox(height: 8),
                        Text(t('solde'), style: const TextStyle(color: Colors.white70)),
                        Text(mru(_soldeActuel),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  );
                },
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () => _rappel(client),
                        icon: const Icon(Icons.send_outlined),
                        label: Text(t('rappel_whatsapp')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Rare : le client lit l'autre langue. On écrit son nom en toutes lettres,
                    // une icône « traduire » n'était pas comprise.
                    TextButton(
                      onPressed: () => _rappel(client, autreLangue: true),
                      child: Text(t('langue_autre'),
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(t('historique'), style: Theme.of(context).textTheme.titleMedium),
                ),
              ),
              Expanded(
                child: StreamBuilder(
                  stream: _historique,
                  builder: (context, snap) {
                    final ops = (snap.data as List?) ?? const [];
                    if (ops.isEmpty) return Center(child: Text(t('aucune_operation')));
                    return ListView.separated(
                      itemCount: ops.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) => _LigneOperation(
                        op: Map.of(ops[i] as Map),
                        onAnnuler: (op) => _annuler(op),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LigneOperation extends StatelessWidget {
  const _LigneOperation({required this.op, required this.onAnnuler});

  final Map op;
  final void Function(Map op) onAnnuler;

  @override
  Widget build(BuildContext context) {
    final type = op['type'] as String? ?? '';
    final montant = op['montant_mru'] as int? ?? 0;
    final annulee = (op['est_annulee'] as int? ?? 0) == 1;
    final description = op['description'] as String?;
    final moyen = op['moyen'] as String?;
    final par = (op['saisi_par_nom'] as String?) ?? afficherTelephone(op['saisi_par_tel'] as String?);

    final IconData icone;
    final Color couleur;
    String signe;
    switch (type) {
      case 'credit':
        icone = Icons.arrow_upward;
        couleur = rouge;
        signe = '+';
      case 'paiement':
        icone = Icons.arrow_downward;
        couleur = vert;
        signe = '−';
      default:
        icone = Icons.undo;
        couleur = Colors.black54;
        signe = op['type_annule'] == 'credit' ? '−' : '+';
    }

    final details = <String>[
      dateCourte(op['saisi_le'] as String?),
      if (moyen != null) t(moyen),
      if (par.isNotEmpty) par,
    ].join(' · ');

    final peutAnnuler = type != 'annulation' && !annulee;
    return ListTile(
      // Un simple toucher propose l'annulation (avec confirmation).
      onTap: peutAnnuler ? () => onAnnuler(op) : null,
      onLongPress: peutAnnuler ? () => onAnnuler(op) : null,
      leading: Icon(icone, color: couleur),
      title: Text(
        [t(type), if (description != null && description.isNotEmpty) description].join(' · '),
        style: TextStyle(decoration: annulee ? TextDecoration.lineThrough : null),
      ),
      subtitle: Text(annulee ? '$details · ${t('annulee')}' : details),
      trailing: Text(
        '$signe${mru(montant)}',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: annulee ? Colors.black38 : couleur,
          fontWeight: FontWeight.w700,
          fontSize: 16,
          decoration: annulee ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }
}
