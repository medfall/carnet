import 'package:flutter/material.dart';

import '../i18n.dart';
import '../notifications.dart';
import '../push.dart';
import '../reglages.dart';
import '../theme.dart';

/// Cloche de l'espace client : être prévenu, ou non, quand un crédit est noté.
class BoutonNotifClient extends StatelessWidget {
  const BoutonNotifClient({
    super.key,
    this.autorisees = notificationsAutorisees,
    this.demander = demanderAutorisation,
    this.inscrire = inscrireTelephone,
  });

  final Future<bool> Function() autorisees;
  final Future<void> Function() demander;
  final Future<void> Function() inscrire;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: notifCredit,
      builder: (context, actif, _) => IconButton(
        tooltip: t('notifications'),
        icon: Icon(actif ? Icons.notifications_outlined : Icons.notifications_off_outlined),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          builder: (_) => _Reglage(this),
        ),
      ),
    );
  }
}

class _Reglage extends StatefulWidget {
  const _Reglage(this.actions);

  final BoutonNotifClient actions;

  @override
  State<_Reglage> createState() => _ReglageState();
}

class _ReglageState extends State<_Reglage> {
  /// Le téléphone lui-même refuse les notifications de Carnet.
  bool _bloquees = false;

  @override
  void initState() {
    super.initState();
    _verifier();
  }

  Future<void> _verifier() async {
    final ok = await widget.actions.autorisees();
    if (mounted) setState(() => _bloquees = !ok);
  }

  Future<void> _changer(bool actif) async {
    await changerNotifCredit(actif);
    if (actif) await widget.actions.demander();
    await _verifier();
    await widget.actions.inscrire();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: ValueListenableBuilder(
          valueListenable: notifCredit,
          builder: (context, actif, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('notif_credit'), style: Theme.of(context).textTheme.titleMedium),
                subtitle: Text(t('notif_credit_info')),
                value: actif,
                activeThumbColor: vert,
                onChanged: _changer,
              ),
              if (actif && _bloquees)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(t('notif_bloquees'), style: const TextStyle(color: rouge)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
