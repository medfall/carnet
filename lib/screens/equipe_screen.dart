import 'package:flutter/material.dart';

import '../abonnement.dart';
import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../theme.dart';
import 'abonnement_screen.dart';

/// Gestion de l'équipe (patron uniquement) : ajouter un employé par son numéro.
class EquipeScreen extends StatefulWidget {
  const EquipeScreen({super.key, required this.boutiqueId});

  final String boutiqueId;

  @override
  State<EquipeScreen> createState() => _EquipeScreenState();
}

class _EquipeScreenState extends State<EquipeScreen> {
  late final Stream _membres = db.watch(
    'SELECT * FROM membres WHERE boutique_id = ? ORDER BY role DESC, cree_le',
    parameters: [widget.boutiqueId],
  );

  /// Vrai si la formule permet un téléphone actif de plus ; sinon explique pourquoi.
  Future<bool> _placeLibre() async {
    final droits = await lireDroits(widget.boutiqueId);
    final nb = await nbTelephonesActifs(widget.boutiqueId);
    if (droits.peutAjouterTelephone(nb)) return true;
    if (mounted) {
      await afficherLimiteAtteinte(
        context,
        message: tn(
          abonnementVisible ? 'limite_telephones' : 'limite_telephones_simple',
          droits.formule.maxTelephones,
        ),
        boutiqueId: widget.boutiqueId,
        estPatron: true,
      );
    }
    return false;
  }

  Future<void> _ajouter() async {
    if (!await _placeLibre()) return;
    if (!mounted) return;
    final nom = TextEditingController();
    final tel = TextEditingController();
    String? erreur;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(t('ajouter_employe')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(t('employe_explication'), style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 12),
              TextField(
                controller: nom,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: t('nom')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tel,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: t('telephone'),
                  prefixText: '+222 ',
                  errorText: erreur,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('annuler'))),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(88, 44)),
              onPressed: () {
                if (normaliserTelephone(tel.text) == null) {
                  setLocal(() => erreur = t('telephone_invalide'));
                } else {
                  Navigator.pop(ctx, true);
                }
              },
              child: Text(t('enregistrer')),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await db.execute(
        'INSERT INTO membres (id, boutique_id, telephone, nom, role, actif, cree_le) '
        'VALUES (?, ?, ?, ?, ?, 1, ?)',
        [
          nouvelId(),
          widget.boutiqueId,
          normaliserTelephone(tel.text),
          nom.text.trim().isEmpty ? null : nom.text.trim(),
          'employe',
          maintenant(),
        ],
      );
    }
  }

  Future<void> _basculer(Map m, String nom) async {
    final actif = (m['actif'] as int? ?? 1) == 1;
    if (!actif && !await _placeLibre()) return;
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t(actif ? 'desactiver_titre' : 'reactiver_titre').replaceAll('{nom}', nom)),
        content: Text(t(actif ? 'desactiver_detail' : 'reactiver_detail')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('annuler'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t(actif ? 'desactiver' : 'reactiver'),
                style: TextStyle(color: actif ? rouge : vert)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await db.execute('UPDATE membres SET actif = ? WHERE id = ?', [actif ? 0 : 1, m['id']]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('equipe'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _ajouter,
        icon: const Icon(Icons.person_add),
        label: Text(t('ajouter_employe')),
      ),
      body: StreamBuilder(
        stream: _membres,
        builder: (context, snap) {
          final lignes = (snap.data as List?) ?? const [];
          return ListView.separated(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: lignes.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final Map m = Map.of(lignes[i] as Map);
              final patron = m['role'] == 'patron';
              final actif = (m['actif'] as int? ?? 1) == 1;
              final moi = m['user_id'] == utilisateurId;
              final etat = <String>[
                patron ? t('patron') : t('employe'),
                if (m['user_id'] == null) t('en_attente_connexion'),
                actif ? t('actif') : t('inactif'),
              ].join(' · ');
              final nom = (m['nom'] as String?) ?? '';
              final tel = isoler(afficherTelephone(m['telephone'] as String?));
              final titre = nom.isEmpty ? tel : nom;
              return ListTile(
                leading: Icon(patron ? Icons.star : Icons.person,
                    color: actif ? vert : Colors.black26),
                title: Text(titre,
                    style: TextStyle(color: actif ? null : Colors.black45)),
                subtitle: Text(nom.isEmpty ? etat : '$tel · $etat'),
                trailing: patron || moi
                    ? null
                    : Switch(
                        value: actif,
                        onChanged: (_) => _basculer(m, titre),
                      ),
              );
            },
          );
        },
      ),
    );
  }
}
