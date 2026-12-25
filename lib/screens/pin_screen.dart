import 'package:flutter/material.dart';

import '../db/database.dart';
import '../i18n.dart';
import '../securite.dart';
import '../theme.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/etat_sync.dart';
import '../widgets/signature_beltech.dart';

/// Écran du code PIN : création (saisie puis confirmation) ou déverrouillage.
class PinScreen extends StatefulWidget {
  const PinScreen({
    super.key,
    required this.creation,
    required this.onValide,
    this.enAttente = operationsEnAttente,
    this.deconnecter = seDeconnecter,
  });

  /// Vrai pour choisir un nouveau code, faux pour déverrouiller.
  final bool creation;
  final VoidCallback onValide;

  final Future<int> Function() enAttente;
  final Future<void> Function() deconnecter;

  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String _saisie = '';
  String? _premier; // création : premier code saisi, en attente de confirmation
  String? _message;
  bool _occupe = false;

  String get _titre {
    if (!widget.creation) return t('pin_entrer');
    return _premier == null ? t('pin_choisir') : t('pin_confirmer');
  }

  Future<void> _touche(String chiffre) async {
    if (_occupe || _saisie.length >= longueurPin) return;
    setState(() {
      _saisie += chiffre;
      _message = null;
    });
    if (_saisie.length == longueurPin) await _complet();
  }

  void _effacer() {
    if (_saisie.isEmpty) return;
    setState(() => _saisie = _saisie.substring(0, _saisie.length - 1));
  }

  Future<void> _complet() async {
    final code = _saisie;
    setState(() => _occupe = true);
    try {
      if (widget.creation) {
        if (_premier == null) {
          setState(() {
            _premier = code;
            _saisie = '';
          });
        } else if (_premier == code) {
          await definirPin(code);
          widget.onValide();
        } else {
          setState(() {
            _premier = null;
            _saisie = '';
            _message = t('pin_different');
          });
        }
      } else {
        final restants = await verifierPin(code);
        if (restants == null) {
          widget.onValide();
        } else if (restants == 0) {
          await widget.deconnecter();
        } else {
          setState(() {
            _saisie = '';
            _message = t('pin_faux').replaceAll('{n}', '$restants');
          });
        }
      }
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  /// Seul endroit d'où l'on quitte vraiment le compte : code oublié ou autre numéro.
  Future<void> _oublie() async {
    final attente = await widget.enAttente();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('pin_oublie')),
        scrollable: true,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('pin_oublie_info')),
            if (attente > 0) ...[
              const SizedBox(height: 12),
              Text(t('deconnexion_attente'), style: const TextStyle(color: rouge)),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t('annuler'))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('pin_reconnecter'), style: const TextStyle(color: rouge)),
          ),
        ],
      ),
    );
    if (ok == true) await widget.deconnecter();
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('app')), actions: const [BoutonLangue()]),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 32),
            const Icon(Icons.lock_outline, size: 56, color: vert),
            const SizedBox(height: 16),
            Text(_titre, style: style.titleLarge, textAlign: TextAlign.center),
            if (widget.creation && _premier == null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(t('pin_info'), textAlign: TextAlign.center, style: style.bodySmall),
              ),
            ],
            const SizedBox(height: 24),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < longueurPin; i++)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: i < _saisie.length ? vert : Colors.transparent,
                        border: Border.all(color: vert, width: 2),
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 56,
              child: Center(
                child: _message == null
                    ? null
                    : Text(_message!,
                        textAlign: TextAlign.center, style: const TextStyle(color: rouge)),
              ),
            ),
            const Spacer(),
            _Pave(onChiffre: _touche, onEffacer: _effacer),
            if (!widget.creation)
              TextButton(onPressed: _occupe ? null : _oublie, child: Text(t('pin_oublie'))),
            const SignatureBelTech(),
          ],
        ),
      ),
    );
  }
}

class _Pave extends StatelessWidget {
  const _Pave({required this.onChiffre, required this.onEffacer});

  final ValueChanged<String> onChiffre;
  final VoidCallback onEffacer;

  @override
  Widget build(BuildContext context) {
    Widget touche(String c) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: SizedBox(
              height: 64,
              child: OutlinedButton(
                onPressed: () => onChiffre(c),
                child: Text(c, style: const TextStyle(fontSize: 26)),
              ),
            ),
          ),
        );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          children: [
            for (final ligne in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
            ])
              Row(children: [for (final c in ligne) touche(c)]),
            Row(
              children: [
                const Expanded(child: SizedBox()),
                touche('0'),
                Expanded(
                  child: SizedBox(
                    height: 64,
                    child: IconButton(
                      onPressed: onEffacer,
                      icon: const Icon(Icons.backspace_outlined),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
