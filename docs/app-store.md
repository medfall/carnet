# App Store : textes et réponses à copier

À copier dans App Store Connect. Identifiant de l'appli (bundle ID) : `mr.carnetcredit.carnetCredit`. Il ne peut plus changer après le premier envoi.

## 1. Fiche

### Français (langue principale)

**Name (30 caractères max.)** : Carnet كرنة : crédit boutique

**Subtitle (30 caractères max.)** : Qui vous doit quoi, hors ligne

**Keywords (100 max.)** : boutique,dette,créance,client,commerce,solde,paiement,cahier,épicerie,rappel,Mauritanie,MRU

**Description**

Carnet remplace le cahier de crédit de la boutique.

Notez en quelques secondes ce que chaque client prend à crédit et ce qu'il rembourse. Carnet calcule le solde tout seul et vous montre d'un coup d'œil qui vous doit quoi.

• Fonctionne sans réseau : tout est enregistré sur le téléphone, puis sauvegardé dès que la connexion revient.
• Reprenez votre ancien cahier en le dictant, en arabe ou en français.
• Clients en retard en rouge, et un rappel chaque matin pour savoir qui relancer.
• Rappel WhatsApp au client, en arabe ou en français, en un geste.
• Paiements en espèces, Bankily, Masrvi ou Sedad.
• Travaillez à plusieurs : ajoutez un assistant, qui note les crédits mais ne peut rien effacer.
• Une opération ne se modifie jamais : l'historique reste juste et vérifiable.
• Protégé par un code à 4 chiffres, données chiffrées sur le téléphone.
• Interface en arabe et en français.

Connexion simple avec un code reçu sur WhatsApp.

### Arabe

**Name** : كرنة Carnet – دفتر الديون

**Subtitle** : من عليه كم، بدون إنترنت

**Keywords** : دكان,متجر,دين,زبون,رصيد,تسديد,بقالة,حساب,تذكير,موريتانيا

**Description**

تطبيق كرنة يعوّض دفتر الديون في الدكان.

سجّل في ثوانٍ ما يأخذه كل زبون بالدَّين وما يسدّده. التطبيق يحسب الرصيد تلقائياً ويريك بنظرة واحدة من عليه كم.

• يعمل بدون إنترنت: كل شيء يُحفظ في الهاتف ثم يُرسل عند عودة الشبكة.
• انقل دفترك الورقي بصوتك، بالعربية أو بالفرنسية.
• الزبائن المتأخرون باللون الأحمر، وتذكير كل صباح بمن يجب تذكيره.
• تذكير الزبون عبر واتساب، بالعربية أو بالفرنسية، بلمسة واحدة.
• الدفع نقداً أو عبر بنكيلي أو مصرفي أو سداد.
• العمل مع مساعد: يسجّل الديون لكنه لا يستطيع حذف أي شيء.
• لا تُعدَّل أي عملية أبداً: السجل يبقى صحيحاً.
• محمي برمز من 4 أرقام، والبيانات مشفّرة في الهاتف.
• الواجهة بالعربية والفرنسية.

الدخول برمز يصلك على واتساب.

### Informations générales

- Category : Business.
- Price : Free.
- Privacy Policy URL : https://medfall.github.io/carnet/confidentialite.html
- Support URL : https://medfall.github.io/carnet/aide.html
- Pays : 173, sans la France (voir « Chiffrement » plus bas) ni la Chine continentale (évaluation de sécurité exigée). Pas de Mac ni de Vision Pro : jamais essayés.
- Âge : 4+ (aucun contenu sensible).
- Captures d'écran : iPhone seulement (l'appli n'est pas proposée en version iPad). Fichiers 1206 × 2622 (« iPhone avec Dynamic Island, écran moyen », seule taille obligatoire) dans `logo/app-store/`, données inventées.

## 2. App Privacy (données collectées)

Aucune donnée ne sert au suivi publicitaire (« Tracking » : No).

| Type chez Apple | Quoi | Lié à l'utilisateur | Usage |
|---|---|---|---|
| Contact Info › Name | nom du boutiquier, des assistants, des clients saisis | Oui | App Functionality |
| Contact Info › Phone Number | connexion, clients saisis | Oui | App Functionality |
| Financial Info › Other Financial Info | crédits et paiements notés | Oui | App Functionality |
| User Content › Other User Content | notes, descriptions, nom et quartier de la boutique | Oui | App Functionality |
| Identifiers › User ID | identifiant du compte | Oui | App Functionality |
| Diagnostics › Crash Data, Performance Data | rapports Sentry, sans utilisateur ni données de client | Non | App Functionality |
| Usage Data › Product Interaction | heure de dernière utilisation, effacée en moins de 2 heures ; à partir de la version qui envoie le signal de présence | Oui | Analytics |

Les notifications au client ne sont pas encore actives sur iPhone. À leur activation (clé APNs), ajouter « Identifiers › Device ID », lié à l'utilisateur, usage App Functionality.

## 3. Examen par Apple (App Review Information)

- « Sign-in required » : Oui. Donner un numéro de test et son code fixe (réglage Supabase, à garder valable pendant l'examen).
- Notes à coller :

> Carnet is a bookkeeping notebook for small shop owners in Mauritania. It records what customers owe the shop. It does not lend money, process payments or connect to any bank: "Bankily", "Masrvi" and "Sedad" are only labels noting how a customer paid.
> Sign in with the test phone number and the fixed code provided; no message is sent. The country code +222 is already filled in.
> The app is in French and Arabic; the button at the top of the screen switches language.
> All features are free. Account deletion: menu (three dots, top right) > "Paramètres" > "Supprimer mon compte".

## 4. Points à surveiller

- **Abonnement** : sur iPhone, l'écran « Mon abonnement » et les codes d'activation sont cachés (règle 3.1.1). Tant que le lancement est gratuit, il n'y a rien à vendre. Avant d'y mettre fin, prévoir l'achat intégré Apple ou une autre solution acceptée.
- **Compte Individual** : Apple demande qu'une appli de services financiers soit envoyée par une société (règle 5.1.1 ix). Carnet n'est qu'un carnet de notes ; les notes ci-dessus le disent clairement pour éviter la confusion.
- **Chiffrement (Export Compliance)** : l'appli chiffre sa base locale avec SQLCipher (AES). Réponses données à Apple le 30/12/2026 : « algorithmes de chiffrement standard », distribution en France « Non ». La question revient à chaque envoi. Pour ajouter la France, Apple demande une déclaration de chiffrement française.
- **Union européenne** : pour distribuer dans l'UE, il faut déclarer le statut « trader ». Sinon, ne pas cocher les pays de l'UE.
