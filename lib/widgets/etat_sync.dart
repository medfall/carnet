import 'package:flutter/material.dart';
import 'package:powersync_sqlcipher/powersync.dart';

import '../db/database.dart';
import '../i18n.dart';

/// Petite pastille : « tout est sauvegardé », « 3 en attente d'envoi » ou « hors ligne ».
class EtatSync extends StatefulWidget {
  const EtatSync({super.key});

  @override
  State<EtatSync> createState() => _EtatSyncState();
}

class _EtatSyncState extends State<EtatSync> {
  late final Stream<int> _attente = _fileAttente();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<SyncStatus>(
      stream: db.statusStream,
      initialData: db.currentStatus,
      builder: (context, statut) {
        final connecte = statut.data?.connected ?? false;
        return StreamBuilder<int>(
          stream: _attente,
          builder: (context, snap) {
            final attente = snap.data ?? 0;
            final IconData icone;
            final String texte;
            if (attente > 0) {
              icone = connecte ? Icons.cloud_upload_outlined : Icons.cloud_off_outlined;
              texte = t('sync_attente').replaceAll('{n}', '$attente');
            } else if (!connecte) {
              icone = Icons.cloud_off_outlined;
              texte = t('sync_hors_ligne');
            } else {
              icone = Icons.cloud_done_outlined;
              texte = t('sync_ok');
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icone, size: 16, color: Colors.white70),
                const SizedBox(width: 6),
                Text(texte, style: const TextStyle(color: Colors.white70, fontSize: 13)),
              ],
            );
          },
        );
      },
    );
  }
}

/// Relit la taille de la file d'envoi toutes les 2 secondes.
Stream<int> _fileAttente() async* {
  yield await operationsEnAttente();
  yield* Stream.periodic(const Duration(seconds: 2)).asyncMap((_) => operationsEnAttente());
}

/// Nombre d'opérations encore dans la file d'envoi.
Future<int> operationsEnAttente() async {
  final r = await db.get('SELECT COUNT(*) AS n FROM ps_crud');
  return r['n'] as int? ?? 0;
}
