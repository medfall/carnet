import 'package:flutter/material.dart';

import '../db/database.dart';
import '../db/requetes.dart';
import '../format.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/etat_sync.dart';
import 'client_form.dart';
import 'client_screen.dart';
import 'equipe_screen.dart';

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
  late final Stream _clients = db.watch(sqlSoldesClients, parameters: [widget.boutiqueId]);
  late final Stream _erreurs = db.watch('SELECT COUNT(*) AS n FROM erreurs_sync');

  Future<void> _ajouterClient() async {
    final id = await afficherFormulaireClient(context, boutiqueId: widget.boutiqueId);
    if (id != null && mounted) _ouvrirClient(id);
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

  Future<void> _deconnexion() async {
    final attente = await operationsEnAttente();
    if (!mounted) return;
    if (attente > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(t('deconnexion_attente')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('annuler'))),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(t('deconnecter_quand_meme'), style: const TextStyle(color: rouge)),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    await seDeconnecter();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.boutiqueNom),
        actions: [
          const BoutonLangue(),
          PopupMenuButton<String>(
            onSelected: (choix) {
              if (choix == 'equipe') {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => EquipeScreen(boutiqueId: widget.boutiqueId),
                ));
              } else if (choix == 'deconnexion') {
                _deconnexion();
              }
            },
            itemBuilder: (_) => [
              if (widget.estPatron) PopupMenuItem(value: 'equipe', child: Text(t('equipe'))),
              PopupMenuItem(value: 'deconnexion', child: Text(t('deconnexion'))),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouterClient,
        icon: const Icon(Icons.person_add_alt_1),
        label: Text(t('nouveau_client')),
      ),
      body: StreamBuilder(
        stream: _clients,
        builder: (context, snap) {
          final lignes = (snap.data as List?) ?? const [];
          var total = 0;
          var nbCredit = 0;
          for (final l in lignes) {
            final s = l['solde'] as int? ?? 0;
            if (s > 0) {
              total += s;
              nbCredit++;
            }
          }
          final filtre = _recherche.trim().toLowerCase();
          final visibles = filtre.isEmpty
              ? lignes
              : lignes.where((l) {
                  final nom = (l['nom'] as String? ?? '').toLowerCase();
                  final tel = l['telephone'] as String? ?? '';
                  return nom.contains(filtre) || tel.contains(filtre);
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
                    Text(t('total_du'), style: const TextStyle(color: Colors.white70)),
                    Text(mru(total),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700)),
                    Text('$nbCredit ${t('clients_credit')}',
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              _BandeauErreurs(stream: _erreurs),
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
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(t('aucun_client'), textAlign: TextAlign.center),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: 96),
                        itemCount: visibles.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, i) => _LigneClient(
                          ligne: visibles[i],
                          onTap: () => _ouvrirClient(visibles[i]['id'] as String),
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

class _LigneClient extends StatelessWidget {
  const _LigneClient({required this.ligne, required this.onTap});

  final dynamic ligne;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final solde = ligne['solde'] as int? ?? 0;
    final nom = ligne['nom'] as String? ?? '';
    final jours = joursDepuis(ligne['dernier_paiement_le'] as String?) ??
        joursDepuis(ligne['dernier_credit_le'] as String?);
    final enRetard = solde > 0 && jours != null && jours >= 30;
    String sousTitre = afficherTelephone(ligne['telephone'] as String?);
    if (solde > 0 && jours != null) {
      final quand = jours == 0 ? t('aujourdhui') : t('il_y_a_jours').replaceAll('{n}', '$jours');
      sousTitre = sousTitre.isEmpty ? quand : '$sousTitre · $quand';
    }
    return ListTile(
      onTap: onTap,
      minVerticalPadding: 12,
      leading: CircleAvatar(
        backgroundColor: enRetard ? rouge.withValues(alpha: 0.12) : vert.withValues(alpha: 0.12),
        foregroundColor: enRetard ? rouge : vert,
        child: Text(nom.isEmpty ? '?' : nom.characters.first.toUpperCase()),
      ),
      title: Text(nom, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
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

/// Bandeau visible si le serveur a refusé des envois (droits, données invalides).
class _BandeauErreurs extends StatelessWidget {
  const _BandeauErreurs({required this.stream});

  final Stream stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: stream,
      builder: (context, snap) {
        final lignes = (snap.data as List?) ?? const [];
        final n = lignes.isEmpty ? 0 : (lignes.first['n'] as int? ?? 0);
        if (n == 0) return const SizedBox.shrink();
        return MaterialBanner(
          backgroundColor: rouge.withValues(alpha: 0.08),
          leading: const Icon(Icons.error_outline, color: rouge),
          content: Text(t('erreurs_sync').replaceAll('{n}', '$n')),
          actions: [
            TextButton(
              onPressed: () => db.execute('DELETE FROM erreurs_sync'),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }
}
