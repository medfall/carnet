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
  mes_dettes.dart            espace client : ce que je dois, par boutique
  relances.dart              clients à relancer, prévus jour par jour pour le rappel quotidien
  push.dart                  notification au client quand un crédit est noté (Firebase)
  cahier.dart                « Reprendre mon cahier » : comprendre une phrase dictée, enregistrer la liste
  dictee.dart                dictée du téléphone (speech_to_text)
  abonnement.dart            formules, droits de la boutique, codes d'activation
supabase/migrations/         0001 à 0012 appliquées sur carnet-credit ; 0013, 0015 et 0016 : tableau de bord d'administration
supabase/functions/          notifier-credit : envoie la notification au client
supabase/tests/              tests SQL (voir l'en-tête du fichier)
admin/                       tableau de bord d'administration (site Vercel, voir section 7)
docs/                        pages publiques (confidentialité, suppression de compte), textes Google Play et schéma d'architecture. Les pages en ligne sont servies par le dépôt public medfall/medfall.github.io (dossier carnet/) : y recopier tout changement
powersync/sync-rules.yaml    qui reçoit quelles données
.github/workflows/           compilation automatique de l'APK et vérification iPhone
ios-modeles/                 icône iPhone, copiée dans ios/ par setup.sh
android-modeles/             icônes Android, copiées dans android/ par setup.sh
```

## Architecture

![Schéma d'architecture de Carnet : les deux espaces de l'appli, les services et leurs coûts](docs/architecture.svg)

## Ce que fait la V1

- Connexion par code reçu sur WhatsApp (ou par SMS, selon `CANAL_CODE`).
- Création de la boutique, dont le créateur devient le boutiquier.
- Liste « qui me doit quoi » avec le total dû, la recherche, et les clients en retard en rouge (seuil réglable : 15, 30 ou 60 jours, 30 par défaut).
- Bandeau « N clients à relancer » au-dessus de la liste : en le touchant, la liste ne montre plus qu'eux. Un client relancé depuis moins de 7 jours n'est pas recompté.
- Rappel quotidien au boutiquier (notification locale, sans serveur), à 9 h par défaut. Rien n'est envoyé s'il n'y a personne à relancer. Les 30 prochains jours sont programmés à l'avance, chacun avec ses propres chiffres : le rappel reste juste même si l'appli n'est pas ouverte. Menu ⋮ › Paramètres › Notifications pour changer le seuil, l'heure, ou le couper.
- Fiche client : solde, historique, saisie d'un crédit ou d'un paiement avec un pavé numérique (espèces, Bankily, Masrvi ou Sedad). La date est modifiable (aujourd'hui par défaut, jamais dans le futur).
- Crédits payés : Paiement › « Choisir les crédits payés » (dès deux crédits à régler), puis le boutiquier coche ceux que le client rembourse. Ils sont barrés, suivis de 0, avec la date du paiement. Une somme donnée sans cocher va sur les crédits les plus anciens. Filtres Tout / À régler / Payé, aussi dans l'espace client, dès qu'il y a du payé et du non payé. Appliquer la migration 0012 **avant** de distribuer cette version : sans elle, le serveur refuse les paiements des crédits cochés et l'envoi reste bloqué.
- Premier écran vide : deux gros boutons, « Ajouter un client » et « Reprendre mon cahier ».
- Menu ⋮ de l'accueil, cinq choix : Reprendre mon cahier, Équipe (boutiquier seulement), Ce que je dois, la langue, Paramètres. Dans Paramètres : le numéro du compte, Notifications, À propos, Se déconnecter et, tout en bas, Supprimer mon compte.
- Reprendre mon cahier (Menu ⋮, ou bouton de l'accueil quand il n'y a aucun client) : pour passer du cahier papier à Carnet, le boutiquier dicte (« Ahmed 3 500 », en français ou en arabe) ou tape, client après client, le nom et le total dû. Chaque ligne dictée est montrée en grand et attend « C'est bon » (la dictée peut écrire 3 070 pour 3 270). Une écriture hassaniya connue est proposée, jamais appliquée seule. Carnet apprend des noms validés : il compare ce que la dictée a écrit et le nom gardé par le boutiquier, mot par mot, et propose ces corrections dans les noms suivants (`lib/apprentissage.dart`, table locale `noms_appris` : rien ne quitte le téléphone, aucun montant n'est appris). Un nom ou un montant pas compris reste à compléter. Un nom déjà dans Carnet est en orange : il faut dire si c'est la même personne (le montant s'ajoute à son solde) ou une autre. Rien n'est dans le carnet avant « Tout enregistrer » ; la liste en attente reste sur le téléphone (table locale `lignes_cahier`, chiffrée). Chaque total devient un crédit « Repris du cahier » à la date du jour. Si le téléphone coupe à la première pause, Carnet réécoute et met les morceaux bout à bout ; l'écoute finit après 2,5 s de silence (5 s s'il manque le nom ou le montant), ou en touchant « J'écoute… ». La dictée est celle du téléphone : elle peut demander Internet et n'existe pas en hassaniya (arabe standard ou marocain). Le clavier marche toujours hors ligne.
- Annulation : toucher une opération affiche le bouton pour l'annuler, avec une confirmation. Réservée au boutiquier. Une opération ne se modifie et ne se supprime jamais.
- Rappel WhatsApp en arabe ou en français (visible si le client doit quelque chose), enregistré dans `rappels`.
- Assistants : le boutiquier ajoute un assistant par son numéro. L'assistant voit tous les clients, leurs soldes et leur historique. Il note des crédits et des paiements, ajoute des clients et envoie des rappels, mais ne peut pas annuler. Dans Équipe, un interrupteur permet de le désactiver ou de le réactiver. Un assistant désactivé perd l'accès dès que son téléphone se connecte : les données de la boutique sont effacées de son téléphone, et ses envois sont refusés par le serveur.
- Espace client : une personne dont le numéro figure sur une fiche se connecte avec ce numéro et voit ce qu'elle doit au total et dans chaque boutique, avec l'historique daté (crédits payés ou à régler, paiements). Lecture seule. Il faut du réseau pour mettre à jour ; la dernière version reste lisible hors ligne. Un nouveau compte dont le numéro n'est sur aucune fiche choisit entre « Je suis boutiquier » et « Je suis client ». Un boutiquier y accède par Menu ⋮ › Ce que je dois. Les données viennent de la fonction `mes_dettes()` (migration 0007), qui n'utilise que le numéro vérifié du compte : elles ne passent pas par PowerSync.
- Client prévenu d'un crédit : si son numéro est celui d'un compte Carnet qui accepte les notifications, il en reçoit une (boutique, montant, date) dès que le crédit arrive sur le serveur. Sinon, ou hors ligne, l'appli propose au boutiquier « Prévenir par WhatsApp » avec le message prêt. Pas de notification pour les paiements, les annulations ou un crédit envoyé plus de 7 jours après ; 30 par jour et par client au plus. Android seulement pour l'instant. Le boutiquier peut couper la proposition WhatsApp (Menu ⋮ › Notifications) et le client ses notifications (cloche dans « Ce que je dois »). Pour un client qui les a coupées, l'appli ne propose pas WhatsApp non plus.
- Indicateur de synchronisation (« tout est sauvegardé », « 3 en attente d'envoi », « hors ligne »).
- Interface en arabe (de droite à gauche) et en français.
- Code PIN à 4 chiffres, choisi après la première connexion et demandé à chaque ouverture, puis après 5 minutes en arrière-plan. « Se déconnecter » ferme seulement l'appli : la session reste, seul le code PIN est redemandé. Après 5 erreurs, ou avec « Code oublié ou autre numéro ? », l'appli déconnecte le compte : on se reconnecte avec le code WhatsApp et on choisit un nouveau code.
- Base locale chiffrée avec SQLCipher (`powersync_sqlcipher`). La clé est créée sur le téléphone et rangée dans son coffre (Keystore Android, Trousseau iOS).

- Supprimer mon compte (Menu ⋮ › Paramètres ; directement dans Menu ⋮ côté client) : tout est caché aussitôt, pour toute l'équipe si c'est le créateur de la boutique, et récupérable 30 jours en se reconnectant (« Récupérer mon compte »). Ensuite, une tâche quotidienne (pg_cron, migration 0011) efface tout ; il ne reste que des totaux anonymes dans `private.statistiques` (jour, type, montant, nombre).
  - Demande reçue par e-mail, dans SQL Editor : `select private.supprimer_compte(id) from auth.users where phone = '222XXXXXXXX';`
  - Vérifier que la tâche tourne : `select status, return_message, start_time from cron.job_run_details order by start_time desc limit 5;`

## Formules payantes

| | Gratuit | Pro | Commerçant |
|---|---|---|---|
| Clients | 30 | illimités | illimités |
| Téléphones (boutiquier + assistants) | 1 | 2 | 5 |
| Rappels WhatsApp automatiques | non | 60 / mois (à venir) | 200 / mois (à venir) |
| Export PDF, plusieurs boutiques | non | PDF (à venir) | oui (à venir) |

- **Lancement gratuit (actif par défaut)** : tant qu'il dure, toutes les boutiques ont les droits de Commerçant sans code, et l'écran « Mon abonnement » affiche « Lancement gratuit ». Pour y mettre fin, dans SQL Editor : `update parametres set lancement_gratuit = false;`, ou à une date fixe : `update parametres set fin_lancement = '2027-03-01';`. Les téléphones le reçoivent à la synchro, sans nouvelle version de l'appli.
- Pas de SMS au lancement : les rappels partent par WhatsApp depuis le téléphone du boutiquier, et les codes de connexion par WhatsApp (`CANAL_CODE` = `whatsapp`, réglage par défaut). Les recharges SMS existent côté serveur mais ne sont pas proposées dans l'appli.
- Les valeurs sont dans la table `formules` (migration 0005). Les changer dans Supabase suffit : elles arrivent sur les téléphones par la synchro.
- L'appli ne montre ni prix ni moyen de paiement (règles Google Play). Le boutiquier paie hors de l'appli (Bankily, Masrvi, Sedad, agent), reçoit un code, et le saisit dans Menu ⋮ › Paramètres › Mon abonnement. Il faut du réseau pour saisir un code.
- Sur iPhone, « Mon abonnement » et la saisie de code sont cachés : Apple interdit de débloquer une formule avec un code acheté hors de l'appli (règle 3.1.1). Avant de mettre fin au lancement gratuit, il faudra choisir pour l'iPhone : achat intégré Apple, ou autre solution acceptée par Apple. Voir `docs/app-store.md`.
- Créer des codes, dans SQL Editor (chaque code n'est affiché qu'une fois, seule son empreinte est gardée) :
  ```sql
  select * from private.creer_codes('formule', 10, 'pro', 1, null, 'Lot agent X');      -- Pro 1 mois
  select * from private.creer_codes('formule', 5, 'pro', 12, null, 'Pro annuel');        -- Pro 1 an
  select * from private.creer_codes('formule', 5, 'commercant', 1, null, 'Commerçant');
  select type, formule, note, cree_le, utilise_le, boutique_id from private.codes_activation order by cree_le desc;
  ```
- Un code de la même formule prolonge l'abonnement en cours ; un code d'une autre formule repart d'aujourd'hui. 5 codes faux par heure au plus.
- Hors ligne : l'appli applique les limites avec ce qu'elle a reçu à la dernière synchro. Après la date de fin, la formule reste active 7 jours (délai de grâce, aussi côté serveur), puis la boutique revient à Gratuit. Rien n'est effacé : on ne peut simplement plus ajouter de client au-delà de 30, ni d'assistant au-delà de la limite.
- Le serveur refuse un nouveau client au-delà de 30 + 5 (marge pour deux téléphones hors ligne) et un téléphone actif au-delà de la limite. Un refus apparaît dans « Envois refusés ».
- Offrir une formule sans fin (par exemple à un partenaire) : `update abonnements set formule = 'pro', expire_le = null where boutique_id = '…';`

Pas encore dans la V1 : le lien de paiement, la confirmation automatique des paiements (KitPay) et la notification au boutiquier quand un assistant note un crédit.

## 1. Supabase

1. Les migrations 0001 à 0003 sont déjà appliquées sur le projet carnet-credit. La 0004 (refus d'archiver un client qui doit encore de l'argent) reste à exécuter dans **SQL Editor**. Pour un autre projet, exécutez-les toutes dans l'ordre.
2. **Code par WhatsApp (réglage par défaut, `CANAL_CODE` = `whatsapp`) :** en production depuis le 23/12/2026.
   - Expéditeur WhatsApp : +222 34787000 (compte Meta BelTech), dans le Messaging Service Twilio `MG42910e3072702b53438b2e1490dbd258`.
   - **Envoi actuel** : Supabase › Authentication › Sign In / Providers › Phone, fournisseur **Twilio Verify** (Verify Service `VA5f6af46035a2354da8b87958d23effe6`). Message en anglais, choisi par Twilio, 0,05 $ par connexion réussie.
   - **Envoi avec nos modèles** (français ou arabe, phrase de sécurité, expiration 10 min) : fonction Edge `envoyer-code-whatsapp`, branchée sur Authentication › Hooks › **Send SMS hook**. Modèles Twilio `carnet_code_fr` et `carnet_code_ar` (catégorie Authentification, validés par Meta). La langue vient de la métadonnée `langue` du compte, que l'appli tient à jour ; arabe par défaut.
     1. Edge Functions › Secrets : `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_MESSAGING_SERVICE_SID`, `TWILIO_CONTENT_SID_FR`, `TWILIO_CONTENT_SID_AR`.
     2. Authentication › Hooks › Send SMS hook : type HTTPS, URL de la fonction, puis « Generate secret » et collez ce secret dans `SEND_SMS_HOOK_SECRET`.
     3. Mettez la durée de validité du code téléphone à 600 secondes (10 min, comme dans le modèle).
     4. Pour revenir en arrière, désactivez le hook : Twilio Verify reprend la main.
   - Gardez un numéro de test à code fixe pour l'examen Google Play. Les numéros de test ne reçoivent aucun message.
3. **Connexion par SMS (si `CANAL_CODE` = `sms`) :** allez dans Authentication › Sign In / Providers › Phone, activez le téléphone et choisissez **Twilio**. Collez votre Account SID, votre Auth Token et votre Message Service SID. Dans Twilio, utilisez un expéditeur alphanumérique (par exemple `CARNET`), car le réseau Chinguitel refuse les expéditeurs numériques.
4. Pour tester sans payer de SMS, déclarez des numéros de test avec un code fixe dans le même écran, s'il le propose.
5. Dans Authentication › Rate Limits, limitez le nombre de SMS envoyés par heure.

## 2. PowerSync (fait)

1. Instance PowerSync reliée à Supabase par la configuration guidée.
2. Client Auth : **Use Supabase Auth**.
3. Sync Streams : contenu de `powersync/sync-rules.yaml`, validé et déployé. À redéployer après la migration 0005 (flux `formules` et table `abonnements`).
4. L'URL de l'instance (bouton **Connect**) va dans le secret GitHub `POWERSYNC_URL`.

## 3. Compiler l'appli

**Sans installer Flutter, avec GitHub :**
1. Créez un dépôt **privé** sur GitHub et envoyez-y ce dossier.
2. Dans Settings › Secrets and variables › Actions, ajoutez trois secrets : `SUPABASE_URL`, `SUPABASE_ANON_KEY` et `POWERSYNC_URL`. Ajoutez aussi `SENTRY_DSN` pour recevoir les plantages (voir section 4).
3. Dans l'onglet Actions, choisissez **Compiler l'APK** › Run workflow.
4. Une fois la compilation terminée, téléchargez `carnet-credit-apk` en bas de la page, puis installez l'`.apk` sur le téléphone.

**Sur votre ordinateur, avec Flutter installé :**

Copiez `env.example.json` en `env.json` et remplissez-le avec vos adresses et clés. `env.json` n'est pas suivi par git.

```bash
bash setup.sh                                   # une seule fois
flutter run --dart-define-from-file=env.json    # téléphone branché en USB
flutter build apk --dart-define-from-file=env.json
```
Sous Windows, lancez `setup.sh` depuis Git Bash, ou tapez les commandes du script une par une.

## 4. Plantages (Sentry)

L'appli envoie ses plantages à Sentry seulement si `SENTRY_DSN` est fourni à la compilation. Sans lui (développement, `env.json` local), rien n'est envoyé.

Ce qui part : les plantages et les envois refusés par le serveur (table, code d'erreur, nombre d'écritures perdues), avec le type d'erreur, l'endroit dans le code, le modèle de téléphone et la version d'Android. Ce qui ne part pas : l'adresse IP, les captures d'écran, les `debugPrint`, l'utilisateur. Dans les messages d'erreur, toute suite de 3 chiffres ou plus (téléphones, montants, codes) est remplacée par `#`. Voir `lib/suivi_erreurs.dart`.

Réglage :
1. Créez un compte gratuit sur sentry.io, puis un projet de type **Flutter**.
2. Copiez le **DSN** (Settings › Projects › votre projet › Client Keys (DSN)).
3. Dans GitHub, ajoutez-le comme secret `SENTRY_DSN`, puis relancez la compilation.
4. Dans Sentry, Settings › Security & Privacy : activez **Prevent Storing of IP Addresses** et laissez **Data Scrubber** activé.

## 5. Notifications au client (Firebase)

Sans ces réglages, rien ne part et l'appli propose toujours WhatsApp.

1. (Fait le 25/12, projet `carnet-6b31b`, avec l'étape 2.) Sur console.firebase.google.com, créez un projet (Google Analytics inutile), puis ajoutez une application Android avec l'identifiant `com.mr.carnet` (celui de Google Play, réglé par `setup.sh`).
2. Reprenez quatre valeurs dans le `google-services.json` proposé (le fichier lui-même ne sert pas) : `project_id`, `project_number` (= `FIREBASE_SENDER_ID`), `mobilesdk_app_id` (= `FIREBASE_APP_ID`) et `current_key` (= `FIREBASE_API_KEY`). Elles ne sont pas secrètes : elles sont dans `lib/config.dart`, et `env.json` peut les remplacer.
3. Dans Firebase › Paramètres du projet › Comptes de service, générez une clé privée. **Ce fichier est secret** : collez son contenu dans Supabase › Edge Functions › Secrets, sous le nom `FCM_SERVICE_ACCOUNT`, puis supprimez-le. Ne le mettez jamais dans git.
4. (Fait le 25/12 sur carnet-credit, avec l'étape 5.) Exécutez les migrations 0008 à 0010, puis déployez `supabase/functions/notifier-credit` **sans** vérification de JWT (l'appel est protégé par un secret partagé).
5. Dans SQL Editor, mettez en service :
   ```sql
   select vault.create_secret('https://VOTRE-PROJET.supabase.co/functions/v1/notifier-credit', 'notifier_credit_url');
   select vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'notifier_credit_secret');
   ```
   Pour tout couper : `delete from vault.secrets where name = 'notifier_credit_url';`
6. Relancez `bash setup.sh` si le dossier `android/` existait déjà.

## 6. Tests à faire

- [ ] Se connecter avec le code WhatsApp, créer la boutique, ajouter un client.
- [ ] Noter un crédit **en mode avion** : il apparaît tout de suite, avec « 1 en attente d'envoi ».
- [ ] Réactiver le réseau : la pastille passe à « tout est sauvegardé » et la ligne apparaît dans Supabase › Table Editor › operations.
- [ ] Ajouter un assistant, puis se connecter avec son numéro sur un second téléphone : il voit les mêmes clients et historiques.
- [ ] L'assistant note un crédit, et le boutiquier le voit arriver.
- [ ] L'assistant ne peut pas annuler, alors que le boutiquier peut le faire en touchant l'opération.
- [ ] Désactiver l'assistant : dès que son téléphone a du réseau, la boutique disparaît de son appli. Le réactiver : elle revient.
- [ ] Se connecter avec le numéro d'un client noté dans deux boutiques : il voit les deux, le bon total et les dates, et rien d'autre.
- [ ] Noter un crédit à un client qui a Carnet : il reçoit la notification, appli ouverte, en arrière-plan et fermée. Après déconnexion, il n'en reçoit plus.
- [ ] Noter un crédit à un client sans Carnet, puis en mode avion : « Prévenir par WhatsApp » ouvre le bon message.
- [ ] Couper les notifications avec la cloche de « Ce que je dois », noter un crédit : rien n'arrive. Les réactiver : elles reviennent. Entre les deux, le boutiquier ne se voit pas proposer WhatsApp pour ce client.
- [ ] Reprendre mon cahier : dicter 10 vrais noms avec leur total en français, puis en arabe, et compter ceux qui sont justes. Refaire en mode avion. Refuser le micro : le clavier marche encore. Fermer l'appli au milieu : la liste est toujours là.
- [ ] Envoyer un rappel WhatsApp en arabe et en français.
- [ ] Faire 2 000 opérations sur un Android d'entrée de gamme : la liste doit rester fluide.

## 7. Tableau de bord d'administration

Le dossier `admin/` est un site statique, sans build ni dépendance, déployé sur Vercel (dossier racine : `admin`). La page « Chiffres » ne montre que des totaux (`admin_statistiques()`, migration 0013). La page « Historique » cherche une boutique ou un client et montre ses opérations, en lecture seule (migration 0016) ; chaque consultation est notée dans `private.journal_admin`, gardé un an. La base refuse tout compte absent de `private.admins` ou connecté sans code à 6 chiffres.

Ajouter un administrateur :

1. Supabase > Authentication > Users > **Add user** : un e-mail et un long mot de passe, avec **Auto Confirm User**. Prenez un compte à part, pas celui de l'appli : une connexion avec second facteur ferme les autres sessions du compte.
2. SQL Editor : `insert into private.admins (user_id) select id from auth.users where email = '…' and email_confirmed_at is not null;`
3. À la première connexion, le site demande d'ajouter une application de codes.

Retirer un administrateur : `delete from private.admins where user_id = (select id from auth.users where email = '…');`

**En ligne maintenant** : l'appli ouverte appelle `signaler_presence()` toutes les 4 minutes (`lib/presence.dart`, migration 0015), hors PowerSync. Le site relit chaque minute les comptes vus dans les 5 dernières minutes. Les versions de l'appli sans ce signal ne sont pas comptées.

## Monnaie : MRO à l'écran, MRU dans la base

Les boutiquiers comptent en MRO (ancienne ouguiya), les banques en MRU : 10 MRO = 1 MRU.

- **Base, serveur, administration** : toujours en MRU (`montant_mru`, `solde_mru`…).
- **Boutiquier** : tape et lit en MRO. MRU au choix dans ⋮ › Paramètres, pour ce téléphone.
- **Client** (espace client, WhatsApp, notification) : en MRO. Le MRU est montré à un seul
  endroit, sous le total dû, car c'est ce que la banque demandera.
- Un montant en MRO doit finir par 0 : sinon il est refusé, jamais arrondi.

La conversion est faite seulement dans `lib/monnaie.dart` et `lib/format.dart`, et pour la
notification dans `supabase/functions/notifier-credit/message.ts`.
**Futurs paiements (Bankily, Masrvi…)** : envoyer `solde_mru` ou `montant_mru` tel quel, c'est
déjà le montant que la banque attend. Ne pas partir du texte affiché.
