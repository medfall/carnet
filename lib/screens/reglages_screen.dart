import 'package:flutter/material.dart';

import '../i18n.dart';
import '../notifications.dart';
import '../reglages.dart';
import '../theme.dart';

/// Notifications du boutiquier : alerte des retards, et WhatsApp après un crédit.
/// Volontairement peu de choix.
class ReglagesScreen extends StatelessWidget {
  const ReglagesScreen({super.key});

  Future<void> _choisirHeure(BuildContext context) async {
    final choix = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: rappelHeure.value, minute: rappelMinute.value),
    );
    if (choix != null) await changerHeureRappel(choix.hour, choix.minute);
  }

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(t('notifications'))),
      body: ListenableBuilder(
        listenable: Listenable.merge([seuilRetard, rappelActif, rappelHeure, rappelMinute, proposerWhatsapp]),
        builder: (context, _) {
          final heure = TimeOfDay(hour: rappelHeure.value, minute: rappelMinute.value);
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Text(t('retard_apres'), style: style.titleMedium),
              const SizedBox(height: 12),
              SegmentedButton<int>(
                segments: [
                  for (final j in seuilsPossibles)
                    ButtonSegment(
                      value: j,
                      label: Text(t('n_jours').replaceAll('{n}', '$j'),
                          style: const TextStyle(fontSize: 16)),
                    ),
                ],
                selected: {seuilRetard.value},
                showSelectedIcon: false,
                onSelectionChanged: (s) => changerSeuil(s.first),
              ),
              const SizedBox(height: 8),
              Text(t('retard_info'), style: style.bodySmall),
              const Divider(height: 40),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('rappel_quotidien'), style: style.titleMedium),
                subtitle: Text(t('rappel_quotidien_info')),
                value: rappelActif.value,
                activeThumbColor: vert,
                onChanged: (v) async {
                  await changerRappelActif(v);
                  if (v) await demanderAutorisation();
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                enabled: rappelActif.value,
                leading: const Icon(Icons.schedule),
                title: Text(t('heure_rappel')),
                trailing: Text(heure.format(context),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                onTap: () => _choisirHeure(context),
              ),
              const Divider(height: 40),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t('proposer_whatsapp'), style: style.titleMedium),
                subtitle: Text(t('proposer_whatsapp_info')),
                value: proposerWhatsapp.value,
                activeThumbColor: vert,
                onChanged: changerProposerWhatsapp,
              ),
            ],
          );
        },
      ),
    );
  }
}
