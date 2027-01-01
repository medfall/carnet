import 'package:flutter/material.dart';

import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../monnaie.dart';
import '../pays.dart';
import '../widgets/champ_telephone.dart';

/// Formulaire d'ajout ou de modification d'un client.
/// Renvoie l'id du client enregistré, ou null si annulé.
Future<String?> afficherFormulaireClient(
  BuildContext context, {
  required String boutiqueId,
  String? clientId,
  String? nom,
  String? telephone,
  int? plafond,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _FormulaireClient(
        boutiqueId: boutiqueId,
        clientId: clientId,
        nom: nom,
        telephone: telephone,
        plafond: plafond,
      ),
    ),
  );
}

class _FormulaireClient extends StatefulWidget {
  const _FormulaireClient({
    required this.boutiqueId,
    this.clientId,
    this.nom,
    this.telephone,
    this.plafond,
  });

  final String boutiqueId;
  final String? clientId;
  final String? nom;
  final String? telephone;
  final int? plafond;

  @override
  State<_FormulaireClient> createState() => _FormulaireClientState();
}

class _FormulaireClientState extends State<_FormulaireClient> {
  late final _nom = TextEditingController(text: widget.nom ?? '');
  late final _telComplet = telephoneAModifier(widget.telephone);
  late final _paysInitial = paysDeLaSaisie(_telComplet, actuel: mauritanie) ?? mauritanie;
  late final _telInitial = paysDeLaSaisie(_telComplet, actuel: mauritanie) == null
      ? _telComplet
      : sansIndicatif(_telComplet, _paysInitial);
  late Pays _pays = _paysInitial;
  late final _tel = TextEditingController(text: _telInitial);
  late final _plafondInitial =
      widget.plafond == null ? '' : '${monnaie.value.depuisMru(widget.plafond!)}';
  late final _plafond = TextEditingController(text: _plafondInitial);
  String? _erreurTel;
  String? _erreurPlafond;

  @override
  void dispose() {
    _nom.dispose();
    _tel.dispose();
    _plafond.dispose();
    super.dispose();
  }

  Future<void> _enregistrer() async {
    final nom = _nom.text.trim();
    if (nom.isEmpty) return;
    String? tel;
    if (widget.clientId != null &&
        _tel.text == _telInitial &&
        _pays.indicatif == _paysInitial.indicatif) {
      // Numéro pas touché : la fiche garde exactement celui qu'elle avait.
      tel = widget.telephone;
    } else if (_tel.text.trim().isNotEmpty) {
      tel = normaliserTelephonePourPays(_tel.text, _pays);
      if (tel == null) {
        setState(() => _erreurTel = t('telephone_invalide_pays'));
        return;
      }
    }
    final saisi = int.tryParse(_plafond.text.replaceAll(RegExp(r'\D'), ''));
    final plafond = saisi == null ? null : monnaie.value.versMru(saisi);
    if (saisi != null && plafond == null) {
      setState(() => _erreurPlafond = t('montant_finit_0'));
      return;
    }
    final id = widget.clientId ?? nouvelId();
    if (widget.clientId == null) {
      await db.execute(
        'INSERT INTO clients (id, boutique_id, nom, telephone, plafond_credit_mru, archive, cree_le, modifie_le) '
        'VALUES (?, ?, ?, ?, ?, 0, ?, ?)',
        [id, widget.boutiqueId, nom, tel, plafond, maintenant(), maintenant()],
      );
    } else {
      await db.execute(
        'UPDATE clients SET nom = ?, telephone = ?, plafond_credit_mru = ?, modifie_le = ? WHERE id = ?',
        [nom, tel, plafond, maintenant(), id],
      );
    }
    if (mounted) Navigator.of(context).pop(id);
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
            Text(widget.clientId == null ? t('nouveau_client') : t('modifier_client'),
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _nom,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(labelText: t('nom')),
            ),
            const SizedBox(height: 12),
            ChampTelephone(
              controller: _tel,
              pays: _pays,
              label: t('telephone_facultatif'),
              onPays: (p) => setState(() {
                _pays = p;
                _erreurTel = null;
              }),
              onChanged: () => setState(() => _erreurTel = null),
            ),
            const SizedBox(height: 6),
            // Sous toute la ligne : le champ du numéro est trop étroit pour ce texte.
            if (_erreurTel != null)
              Text(_erreurTel!,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.error))
            else
              // Le boutiquier doit savoir que ce numéro ouvre l'espace client.
              Text(t('telephone_client_info'), style: Theme.of(context).textTheme.bodySmall),
            // Le plafond n'est proposé qu'en modification : à la création, nom et téléphone suffisent.
            if (widget.clientId != null) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _plafond,
                keyboardType: TextInputType.number,
                textDirection: TextDirection.ltr,
                onChanged: (_) => setState(() => _erreurPlafond = null),
                decoration: InputDecoration(
                  labelText: t('plafond'),
                  errorText: _erreurPlafond,
                  errorMaxLines: 2,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(onPressed: _enregistrer, child: Text(t('enregistrer'))),
          ],
        ),
      ),
    );
  }
}
