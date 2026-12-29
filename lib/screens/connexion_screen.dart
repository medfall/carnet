import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../pays.dart';
import '../widgets/bouton_langue.dart';
import '../widgets/choix_pays.dart';
import '../widgets/signature_beltech.dart';

/// Connexion par numéro de téléphone et code reçu par WhatsApp (ou SMS).
class ConnexionScreen extends StatefulWidget {
  const ConnexionScreen({super.key});

  @override
  State<ConnexionScreen> createState() => _ConnexionScreenState();
}

class _ConnexionScreenState extends State<ConnexionScreen> {
  final _numero = TextEditingController();
  final _code = TextEditingController();
  Pays _pays = mauritanie;
  String? _telephone; // format international sans « + » une fois le code envoyé
  String? _erreur;
  bool _occupe = false;

  @override
  void dispose() {
    _numero.dispose();
    _code.dispose();
    super.dispose();
  }

  /// Un numéro collé ou tapé avec son indicatif (« +33 6… ») change le drapeau,
  /// et l'indicatif, déjà affiché à côté, est retiré du champ.
  void _surNumero(String saisie) {
    final pays = paysDeLaSaisie(saisie, actuel: _pays);
    if (pays == null) return;
    final reste = sansIndicatif(saisie, pays);
    _numero.value = TextEditingValue(
      text: reste,
      selection: TextSelection.collapsed(offset: reste.length),
    );
    setState(() => _pays = pays);
  }

  Future<void> _envoyerCode() async {
    final tel = normaliserTelephonePourPays(_numero.text, _pays);
    if (tel == null) {
      setState(() => _erreur = t('telephone_invalide_pays'));
      return;
    }
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      await supabase.auth.signInWithOtp(
        phone: '+$tel',
        channel: Config.codeParWhatsapp ? OtpChannel.whatsapp : OtpChannel.sms,
        // Langue du message de code pour un nouveau compte (voir envoyer-code-whatsapp).
        data: {'langue': langue.value},
      );
      setState(() => _telephone = tel);
    } catch (e) {
      debugPrint('signInWithOtp : $e');
      // Le détail technique part dans Sentry ; le boutiquier voit un message simple.
      Sentry.captureException(e);
      setState(() => _erreur = t('erreur_envoi_code'));
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  Future<void> _verifier() async {
    final code = _code.text.trim();
    if (code.length < 6) return;
    setState(() {
      _occupe = true;
      _erreur = null;
    });
    try {
      await supabase.auth.verifyOTP(phone: '+$_telephone', token: code, type: OtpType.sms);
      memoriserLangueDuCompte();
      // L'écran change tout seul quand la session arrive (voir main.dart).
    } catch (e) {
      debugPrint('verifyOTP : $e');
      Sentry.captureException(e);
      if (mounted) setState(() => _erreur = t('erreur_reseau'));
    } finally {
      if (mounted) setState(() => _occupe = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final etapeCode = _telephone != null;
    return Scaffold(
      appBar: AppBar(title: Text(t('app')), actions: const [BoutonLangue()]),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 24),
            Center(child: Image.asset('assets/logo.png', width: 80, height: 80)),
            const SizedBox(height: 24),
            if (!etapeCode) ...[
              // Drapeau, indicatif puis numéro : de gauche à droite, aussi en arabe.
              Row(
                textDirection: TextDirection.ltr,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ChoixPays(pays: _pays, onChange: (p) => setState(() => _pays = p)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _numero,
                      keyboardType: TextInputType.phone,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(fontSize: 20, letterSpacing: 1),
                      decoration: InputDecoration(labelText: t('telephone')),
                      onChanged: _surNumero,
                      onSubmitted: (_) => _envoyerCode(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _occupe ? null : _envoyerCode,
                child: Text(t('recevoir_code')),
              ),
            ] else ...[
              Text(afficherTelephone(_telephone),
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                maxLength: 6,
                autofocus: true,
                style: const TextStyle(fontSize: 28, letterSpacing: 8),
                decoration: InputDecoration(
                    labelText: t(Config.codeParWhatsapp ? 'code_whatsapp' : 'code_sms'),
                    counterText: ''),
                onChanged: (v) {
                  if (v.length == 6) _verifier();
                },
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _occupe ? null : _verifier,
                child: Text(t('valider')),
              ),
              TextButton(
                onPressed: _occupe
                    ? null
                    : () => setState(() {
                          _telephone = null;
                          _code.clear();
                        }),
                child: Text(t('changer_numero')),
              ),
            ],
            if (_occupe) ...[
              const SizedBox(height: 16),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_erreur != null) ...[
              const SizedBox(height: 16),
              Text(_erreur!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
            const SizedBox(height: 24),
            Text(t('premiere_connexion'),
                textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 32),
            const SignatureBelTech(),
          ],
        ),
      ),
    );
  }
}
