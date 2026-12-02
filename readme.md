# Carnet de crédit (V1)

Appli Flutter qui fonctionne hors ligne d'abord. Les données sont écrites sur le téléphone, puis synchronisées avec Supabase par PowerSync.

```
lib/
  main.dart                  démarrage et choix de l'écran
  config.dart                lit env.json
  db/schema.dart             tables locales (SQLite)
  db/database.dart           ouverture, synchro, envoi vers Supabase
  db/requetes.dart           calcul des soldes (identique à la vue soldes_clients)
  screens/                   connexion, boutique, accueil, fiche client, saisie, équipe
  i18n.dart                  textes arabe / français et message de rappel
supabase/migrations/         0001, 0002, 0003 (déjà appliquées sur carnet-credit)
powersync/sync-rules.yaml    qui reçoit quelles données
.github/workflows/           compilation automatique de l'APK
```

## Ce que fait la V1

- Connexion par code SMS.
- Création de la boutique, dont le créateur devient le patron.
- Liste « qui me doit quoi » avec le total dû, la recherche, et les clients en retard de plus de 30 jours en rouge.
- Fiche client : solde, historique, saisie d'un crédit ou d'un paiement avec un pavé numérique (espèces, Bankily, Masrvi ou Sedad).
- Annulation par appui long sur une opération, réservée au patron. Une opération ne se modifie et ne se supprime jamais.
- Rappel WhatsApp en arabe ou en français, enregistré dans `rappels`.
- Assistants : le boutiquier ajoute un assistant par son numéro. L'assistant voit tous les clients, leurs soldes et leur historique. Il note des crédits et des paiements, ajoute des clients et envoie des rappels, mais ne peut pas annuler. Dans Équipe, un interrupteur permet de le désactiver ou de le réactiver. Un assistant désactivé perd l'accès dès que son téléphone se connecte : les données de la boutique sont effacées de son téléphone, et ses envois sont refusés par le serveur.
- Indicateur de synchronisation (« tout est sauvegardé », « 3 en attente d'envoi », « hors ligne »).
- Interface en arabe (de droite à gauche) et en français.

Pas encore dans la V1 : le code PIN à l'ouverture, le chiffrement de la base locale (`powersync_sqlcipher`), le lien de paiement, la confirmation automatique des paiements (KitPay) et les notifications.

## 1. Supabase

1. Les migrations 0001 à 0003 sont déjà appliquées sur le projet carnet-credit. Pour un autre projet, exécutez-les dans l'ordre dans **SQL Editor**.
2. **Connexion par SMS :** allez dans Authentication › Sign In / Providers › Phone, activez le téléphone et choisissez **Twilio**. Collez votre Account SID, votre Auth Token et votre Message Service SID. Dans Twilio, utilisez un expéditeur alphanumérique (par exemple `CARNET`), car le réseau Chinguitel refuse les expéditeurs numériques.
3. Pour tester sans payer de SMS, déclarez des numéros de test avec un code fixe dans le même écran, s'il le propose.
4. Dans Authentication › Rate Limits, limitez le nombre de SMS envoyés par heure.

## 2. PowerSync

1. Créez un compte sur powersync.com, puis une instance (l'offre gratuite suffit pour le pilote).
2. Dans Supabase › SQL Editor, créez un compte de lecture pour PowerSync, en choisissant un mot de passe :
   ```sql
   create role powersync_role with replication bypassrls login password 'CHOISISSEZ-UN-MOT-DE-PASSE';
   grant select on all tables in schema public to powersync_role;
   ```
   La publication `powersync` est déjà créée par la migration 0001.
3. Dans PowerSync, reliez la base Supabase : prenez l'hôte de la connexion directe (Supabase › Connect), l'utilisateur `powersync_role` et le mot de passe choisi.
4. Dans PowerSync › Client Auth, activez **Supabase Auth**.
5. Copiez le contenu de `powersync/sync-rules.yaml` dans **Sync Rules**, puis cliquez sur **Deploy**.
6. Copiez l'URL de l'instance dans `env.json`, à la clé `POWERSYNC_URL`.

## 3. Compiler l'appli

**Sans installer Flutter, avec GitHub :**
1. Créez un dépôt **privé** sur GitHub et envoyez-y ce dossier.
2. Dans Settings › Secrets and variables › Actions, ajoutez trois secrets : `SUPABASE_URL`, `SUPABASE_ANON_KEY` et `POWERSYNC_URL`.
3. Dans l'onglet Actions, choisissez **Compiler l'APK** › Run workflow.
4. Une fois la compilation terminée, téléchargez `carnet-credit-apk` en bas de la page, puis installez l'`.apk` sur le téléphone.

**Sur votre ordinateur, avec Flutter installé :**
```bash
bash setup.sh                                   # une seule fois
flutter run --dart-define-from-file=env.json    # téléphone branché en USB
flutter build apk --dart-define-from-file=env.json
```
Sous Windows, lancez `setup.sh` depuis Git Bash, ou tapez les commandes du script une par une.

## 4. Tests à faire

- [ ] Se connecter par SMS, créer la boutique, ajouter un client.
- [ ] Noter un crédit **en mode avion** : il apparaît tout de suite, avec « 1 en attente d'envoi ».
- [ ] Réactiver le réseau : la pastille passe à « tout est sauvegardé » et la ligne apparaît dans Supabase › Table Editor › operations.
- [ ] Ajouter un assistant, puis se connecter avec son numéro sur un second téléphone : il voit les mêmes clients et historiques.
- [ ] L'assistant note un crédit, et le boutiquier le voit arriver.
- [ ] L'assistant ne peut pas annuler, alors que le boutiquier peut le faire par appui long.
- [ ] Désactiver l'assistant : dès que son téléphone a du réseau, la boutique disparaît de son appli. Le réactiver : elle revient.
- [ ] Envoyer un rappel WhatsApp en arabe et en français.
- [ ] Faire 2 000 opérations sur un Android d'entrée de gamme : la liste doit rester fluide.
