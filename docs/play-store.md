# Google Play : textes et réponses à copier

À copier dans la Play Console. Les passages entre [crochets] sont à compléter.

Identifiant de l'appli Android (applicationId) : `com.mr.carnet`, réglé par `setup.sh`. Il ne peut plus changer après le premier envoi. Sur un Mac qui a déjà le dossier android/, relancer `./setup.sh` avant de compiler le .aab.

## 1. Fiche de l'appli (Présence sur le Store › Fiche principale)

### Français (langue par défaut : fr-FR)

**Nom (30 caractères max.)**
Carnet كرنة : crédit boutique

**Description courte (80 caractères max.)**
Le carnet de crédit de votre boutique : qui vous doit quoi, même sans réseau.

**Description complète**
Carnet remplace le cahier de crédit de la boutique.

Notez en quelques secondes ce que chaque client prend à crédit et ce qu'il rembourse. Carnet calcule le solde tout seul et vous montre d'un coup d'œil qui vous doit quoi.

• Fonctionne sans réseau : tout est enregistré sur le téléphone, puis sauvegardé dès que la connexion revient.
• Clients en retard en rouge, et un rappel chaque matin pour savoir qui relancer.
• Rappel WhatsApp au client, en arabe ou en français, en un geste.
• Paiements en espèces, Bankily, Masrvi ou Sedad.
• Travaillez à plusieurs : ajoutez un assistant, qui note les crédits mais ne peut rien effacer.
• Une opération ne se modifie jamais : l'historique reste juste et vérifiable.
• Protégé par un code à 4 chiffres, données chiffrées sur le téléphone.
• Espace client : vos clients se connectent avec leur numéro et voient ce qu'ils doivent dans chaque boutique, avec l'historique. Ils sont prévenus quand vous notez un crédit.
• Interface en arabe et en français.

Connexion simple avec un code reçu sur WhatsApp. Gratuit pendant le lancement.

### Arabe (ajouter la traduction ar)

**الاسم**
كرنة Carnet – دفتر الديون

**وصف قصير**
دفتر الديون لدكانك: من عليه كم، حتى بدون إنترنت.

**الوصف الكامل**
تطبيق كرنة يعوّض دفتر الديون في الدكان.

سجّل في ثوانٍ ما يأخذه كل زبون بالدَّين وما يسدّده. التطبيق يحسب الرصيد تلقائياً ويريك بنظرة واحدة من عليه كم.

• يعمل بدون إنترنت: كل شيء يُحفظ في الهاتف ثم يُرسل عند عودة الشبكة.
• الزبائن المتأخرون باللون الأحمر، وتذكير كل صباح بمن يجب تذكيره.
• تذكير الزبون عبر واتساب، بالعربية أو بالفرنسية، بلمسة واحدة.
• الدفع نقداً أو عبر بنكيلي أو مصرفي أو سداد.
• العمل مع مساعد: يسجّل الديون لكنه لا يستطيع حذف أي شيء.
• لا تُعدَّل أي عملية أبداً: السجل يبقى صحيحاً.
• محمي برمز من 4 أرقام، والبيانات مشفّرة في الهاتف.
• فضاء الزبون: يدخل زبائنك برقمهم ويرون ما عليهم في كل دكان مع السجل، ويصلهم إشعار عند تسجيل دين جديد.
• الواجهة بالعربية والفرنسية.

الدخول برمز يصلك على واتساب. مجاني خلال فترة الإطلاق.

### Images à fournir
- Icône : 512 × 512 px, PNG.
- Image de présentation (feature graphic) : 1024 × 500 px.
- Captures d'écran téléphone : au moins 2 (idéalement 4 à 8), format portrait. Suggestion : liste des clients, fiche client, saisie d'un crédit, rappel WhatsApp.
- Vidéo (facultatif) : lien YouTube. La vidéo pub existante peut servir.

## 2. Catégorie et coordonnées
- Type : Application. Catégorie : Entreprise (Business).
- E-mail de contact : contact@beltech-mr.com
- Règles de confidentialité (URL) : https://medfall.github.io/carnet/confidentialite.html

## 3. Contenu de l'appli (Règles › Contenu de l'appli)

| Question | Réponse |
|---|---|
| Accès à l'appli | Toutes les fonctions demandent une connexion : fournir à Google un numéro de test et son code (voir plus bas). |
| Annonces | Non, l'appli ne contient pas de publicité. |
| Classification du contenu | Questionnaire : catégorie « Utilitaire, productivité… » ; réponses « Non » partout. |
| Public cible | 18 ans et plus. |
| Appli d'actualités | Non. |
| Applis gouvernementales | Non. |
| Fonctionnalités financières | « Aucune de ces fonctionnalités » ou « Autre » : c'est un carnet de suivi, sans prêt ni paiement dans l'appli. |
| Santé | Non. |

**Accès pour l'examen de Google** : Google doit pouvoir se connecter. Il faut un numéro de test qui reçoit un code fixe (à prévoir côté Supabase), à indiquer dans « Accès à l'appli ».

## 4. Sécurité des données (formulaire Data safety)

- L'appli collecte-t-elle ou partage-t-elle des données ? **Oui**.
- Les données sont-elles chiffrées en transit ? **Oui**.
- L'utilisateur peut-il demander la suppression ? **Oui** (dans l'appli et par la page https://medfall.github.io/carnet/suppression-compte.html). Le compte est caché et récupérable 30 jours, puis effacé automatiquement ; il ne reste que des totaux anonymes (jour, type, montant, nombre), décrits sur cette page et dans la politique de confidentialité.

| Type de données | Collectée | Partagée | Obligatoire | Pourquoi |
|---|---|---|---|---|
| Infos personnelles › Nom (boutiquier, assistants, clients saisis) | Oui | Non | Oui | Fonctionnement de l'appli, gestion du compte |
| Infos personnelles › Numéro de téléphone (connexion des boutiquiers, assistants et clients ; clients saisis) | Oui | Non | Oui | Fonctionnement de l'appli, gestion du compte |
| Infos financières › Autres infos financières (crédits et paiements notés) | Oui | Non | Oui | Fonctionnement de l'appli |
| Appareil ou autres identifiants (identifiant d'installation Firebase, pour les notifications) | Oui | Non | Non | Fonctionnement de l'appli |
| Infos et performances de l'appli › Journaux de plantage, Diagnostics | Oui | Non | Oui | Analyse, correction des plantages |
| Activité dans l'appli › Interactions avec l'appli (heure de dernière utilisation, effacée en moins de 2 heures ; à partir de la version qui envoie le signal de présence) | Oui | Non | Oui | Analyse |

Les hébergeurs (Supabase, PowerSync, Google Firebase, Sentry) traitent les données pour notre compte : ce n'est pas un « partage » au sens de Google.

Dictée (« Reprendre mon cahier ») : l'appli demande le micro (autorisation RECORD_AUDIO) quand le boutiquier touche « Dicter ». Carnet n'enregistre pas le son et ne le reçoit pas sur ses serveurs : le service vocal du téléphone (en général Google) l'écoute et renvoie le texte. Avant d'envoyer une version avec la dictée, relire la question « Fichiers audio › Enregistrements vocaux » du formulaire et publier la page de confidentialité à jour.

Un client qui se connecte voit uniquement les crédits notés avec son propre numéro, vérifié par code : ce n'est pas un partage avec un tiers.
