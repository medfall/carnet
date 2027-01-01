import 'package:flutter/material.dart';

import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../monnaie.dart';
import '../theme.dart';
import '../widgets/choix_date.dart';
import '../widgets/choix_moyen.dart';
import '../widgets/operation_notee.dart';

/// Saisie d'un crédit ou d'un paiement avec un gros pavé numérique.
/// L'opération est écrite sur le téléphone tout de suite, même sans réseau.
/// Se ferme en renvoyant l'[OperationNotee], ou null si rien n'a été noté.
class OperationScreen extends StatefulWidget {
  const OperationScreen({
    super.key,
    required this.type,
    required this.boutiqueId,
    required this.clientId,
    required this.clientNom,
    required this.soldeActuel,
    this.plafond,
    this.onChoisirCredits,
  });

  final String type; // 'credit' ou 'paiement'
  final String boutiqueId;
  final String clientId;
  final String clientNom;
  final int soldeActuel;
  final int? plafond;

  /// Paiement : ferme l'écran et laisse cocher les crédits payés sur la fiche.
  /// Null s'il n'y a pas plusieurs crédits à régler.
  final VoidCallback? onChoisirCredits;

  @override
  State<OperationScreen> createState() => _OperationScreenState();
}

class _OperationScreenState extends State<OperationScreen> {
  String _chiffres = '';
  String _moyen = 'especes';
  DateTime? _jour; // null : aujourd'hui
  final _description = TextEditingController();
  bool _occupe = false;

  bool get _estCredit => widget.type == 'credit';

  /// Ce qui est tapé, dans la monnaie du boutiquier.
  int get _saisi => int.tryParse(_chiffres) ?? 0;

  /// En MRU, comme tout ce qui est enregistré. Arrondi tant que la saisie ne
  /// finit pas par 0 : [_enregistrer] la refuse alors.
  int get _montant => _saisi ~/ monnaie.value.parMru;

  /// « Noter » a été touché avec un montant qui ne finit pas par 0.
  bool _pasRond = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _touche(String v) {
    setState(() {
      _pasRond = false;
      if (v == '⌫') {
        if (_chiffres.isNotEmpty) _chiffres = _chiffres.substring(0, _chiffres.length - 1);
      } else if (_chiffres.length < 9) {
        if (_chiffres.isEmpty && (v == '0' || v == '000')) return;
        _chiffres += v;
      }
    });
  }

  Future<void> _enregistrer() async {
    if (_saisi <= 0 || _occupe) return;
    final montant = monnaie.value.versMru(_saisi);
    if (montant == null) return setState(() => _pasRond = true);
    setState(() => _occupe = true);
    final description = _description.text.trim();
    final saisiLe = saisiLePour(_jour);
    final id = nouvelId();
    await db.execute(
      'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, description, moyen, saisi_par, saisi_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        id,
        widget.boutiqueId,
        widget.clientId,
        widget.type,
        montant,
        description.isEmpty ? null : description,
        _estCredit ? null : _moyen,
        utilisateurId,
        saisiLe,
      ],
    );
    if (!mounted) return;
    final OperationNotee notee = (
      id: id,
      type: widget.type,
      montant: montant,
      saisiLe: saisiLe,
      description: description,
    );
    Navigator.of(context).pop(notee);
  }

  String? get _avertissement {
    if (_pasRond) return t('montant_finit_0');
    if (_montant <= 0) return null;
    if (_estCredit && widget.plafond != null && widget.soldeActuel + _montant > widget.plafond!) {
      return t('plafond_depasse');
    }
    if (!_estCredit && _montant > widget.soldeActuel) return t('paiement_superieur');
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final couleur = _estCredit ? rouge : vert;
    final avertissement = _avertissement;
    final choixDate = ChoixDate(jour: _jour, onChange: (j) => setState(() => _jour = j));
    return Scaffold(
      // Le clavier passe par-dessus le pavé : la description et la date restent visibles.
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        backgroundColor: couleur,
        title: Text('${t(widget.type)} · ${widget.clientNom}'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Défile si l'écran est petit : le pavé et le bouton restent toujours visibles.
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                    child: Column(
                      children: [
                        // Bankily, Masrvi… affichent des MRU : le boutiquier compare.
                        // Sur la même ligne, pour que la date reste visible dessous.
                        Text(
                          [
                            t('montant'),
                            if (!_estCredit && monnaie.value != Monnaie.mru && _montant > 0)
                              isoler('= ${montantEn(Monnaie.mru, _montant)}'),
                          ].join('  '),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${grouper(_saisi)} ${monnaie.value.code}',
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: couleur),
                        ),
                        if (avertissement != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(avertissement,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.orange)),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _estCredit
                        ? TextField(
                            controller: _description,
                            decoration: InputDecoration(labelText: t('description'), isDense: true),
                          )
                        : ChoixMoyen(
                            moyen: _moyen,
                            onChange: (m) => setState(() => _moyen = m),
                            suite: [choixDate],
                          ),
                  ),
                  if (_estCredit)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Align(alignment: AlignmentDirectional.centerStart, child: choixDate),
                    ),
                  ],
                ),
              ),
            ),
            // Cas le plus courant : le client règle tout ce qu'il doit.
            if (!_estCredit && widget.soldeActuel > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setState(() {
                            _pasRond = false;
                            _chiffres = '${monnaie.value.depuisMru(widget.soldeActuel)}';
                          }),
                          icon: const Icon(Icons.done_all),
                          label: Text(
                              '${t('tout_paye')}${widget.onChoisirCredits == null ? ' · ' : '\n'}'
                              '\u2066${mru(widget.soldeActuel)}\u2069',
                              textAlign: TextAlign.center),
                        ),
                      ),
                      if (widget.onChoisirCredits != null) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onChoisirCredits!();
                            },
                            icon: const Icon(Icons.checklist),
                            label: Text(t('choisir_credits'), textAlign: TextAlign.center),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            _Pave(onTouche: _touche),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: couleur),
                onPressed: _saisi > 0 && !_occupe ? _enregistrer : null,
                child: Text(_estCredit ? t('noter_credit') : t('noter_paiement')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pavé numérique toujours en chiffres occidentaux, de gauche à droite.
class _Pave extends StatelessWidget {
  const _Pave({required this.onTouche});

  final void Function(String) onTouche;

  static const _touches = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '000', '0', '⌫'];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 2,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          children: [
            for (final v in _touches)
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onTouche(v),
                  child: Center(
                    child: v == '⌫'
                        ? const Icon(Icons.backspace_outlined)
                        : Text(v, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
