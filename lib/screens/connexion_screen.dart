import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../db/database.dart';
import '../format.dart';
import '../i18n.dart';
import '../widgets/bouton_langue.dart';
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
  String? _telephone; // format international sans « + » une fois le code envoyé
  String? _erreur;
  bool _occupe = false;

  @override
  void dispose() {
    _numero.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _envoyerCode() async {
    final tel = normaliserTelephoneInternational(_numero.text);
    if (tel == null) {
      setState(() => _erreur = t('telephone_invalide_international'));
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
              TextField(
                controller: _numero,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontSize: 22, letterSpacing: 2),
                decoration: InputDecoration(
                  labelText: t('telephone'),
                  prefixText: saisieInternationale(_numero.text) ? null : '+222 ',
                  helperText: t('telephone_autre_pays'),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _envoyerCode(),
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
