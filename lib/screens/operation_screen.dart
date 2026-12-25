import 'package:flutter/material.dart';

import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../theme.dart';
import '../widgets/prevenir_client.dart';

/// Saisie d'un crédit ou d'un paiement avec un gros pavé numérique.
/// L'opération est écrite sur le téléphone tout de suite, même sans réseau.
/// Se ferme en renvoyant un [CreditNote] si un crédit a été noté.
class OperationScreen extends StatefulWidget {
  const OperationScreen({
    super.key,
    required this.type,
    required this.boutiqueId,
    required this.clientId,
    required this.clientNom,
    required this.soldeActuel,
    this.plafond,
  });

  final String type; // 'credit' ou 'paiement'
  final String boutiqueId;
  final String clientId;
  final String clientNom;
  final int soldeActuel;
  final int? plafond;

  @override
  State<OperationScreen> createState() => _OperationScreenState();
}

class _OperationScreenState extends State<OperationScreen> {
  String _chiffres = '';
  String _moyen = 'especes';
  final _description = TextEditingController();
  bool _occupe = false;

  bool get _estCredit => widget.type == 'credit';
  int get _montant => int.tryParse(_chiffres) ?? 0;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _touche(String v) {
    setState(() {
      if (v == '⌫') {
        if (_chiffres.isNotEmpty) _chiffres = _chiffres.substring(0, _chiffres.length - 1);
      } else if (_chiffres.length < 9) {
        if (_chiffres.isEmpty && (v == '0' || v == '000')) return;
        _chiffres += v;
      }
    });
  }

  Future<void> _enregistrer() async {
    if (_montant <= 0 || _occupe) return;
    setState(() => _occupe = true);
    final description = _description.text.trim();
    final montant = _montant;
    final saisiLe = maintenant();
    await db.execute(
      'INSERT INTO operations (id, boutique_id, client_id, type, montant_mru, description, moyen, saisi_par, saisi_le) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        nouvelId(),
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
    Navigator.of(context).pop(
      _estCredit ? (montant: montant, saisiLe: saisiLe, description: description) : null,
    );
  }

  String? get _avertissement {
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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: couleur,
        title: Text('${t(widget.type)} · ${widget.clientNom}'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: Column(
                children: [
                  Text(t('montant'), style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(
                    mru(_montant),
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
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final m in const ['especes', 'bankily', 'masrvi', 'sedad'])
                          ChoiceChip(
                            // Le logo reste visible même sélectionné : la sélection
                            // se voit à la couleur et à la bordure.
                            showCheckmark: false,
                            avatar: _LogoMoyen(m),
                            label: Text(t(m)),
                            selected: _moyen == m,
                            side: _moyen == m
                                ? BorderSide(color: Theme.of(context).colorScheme.primary, width: 2)
                                : null,
                            onSelected: (_) => setState(() => _moyen = m),
                          ),
                      ],
                    ),
            ),
            const Spacer(),
            // Cas le plus courant : le client règle tout ce qu'il doit.
            if (!_estCredit && widget.soldeActuel > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _chiffres = '${widget.soldeActuel}'),
                    icon: const Icon(Icons.done_all),
                    label: Text('${t('tout_paye')} · ${mru(widget.soldeActuel)}'),
                  ),
                ),
              ),
            _Pave(onTouche: _touche),
            Padding(
              padding: const EdgeInsets.all(16),
              child: FilledButton(
                style: FilledButton.styleFrom(backgroundColor: couleur),
                onPressed: _montant > 0 && !_occupe ? _enregistrer : null,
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

/// Logo officiel de l'application de paiement (icône des stores),
/// ou un billet pour les espèces.
class _LogoMoyen extends StatelessWidget {
  const _LogoMoyen(this.moyen);

  final String moyen;

  @override
  Widget build(BuildContext context) {
    if (moyen == 'especes') {
      return const Icon(Icons.payments_outlined, size: 22);
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(5),
      child: Image.asset(
        'assets/paiement/$moyen.png',
        width: 24,
        height: 24,
        fit: BoxFit.cover,
        // Si le fichier manque, on garde juste le nom.
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      ),
    );
  }
}
