import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'monnaie.dart';

/// Langue de l'appli (arabe par défaut), mémorisée sur le téléphone.
final langue = ValueNotifier<String>('ar');

/// Faux tant que l'utilisateur n'a pas choisi sa langue (premier lancement).
bool langueChoisie = false;

Future<void> chargerLangue() async {
  final prefs = await SharedPreferences.getInstance();
  langueChoisie = prefs.containsKey('langue');
  langue.value = prefs.getString('langue') ?? 'ar';
}

/// Choix de la langue au premier lancement.
Future<void> choisirLangue(String code) async {
  langueChoisie = true;
  langue.value = code;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('langue', code);
  memoriserLangueDuCompte();
}

Future<void> changerLangue() async {
  langueChoisie = true;
  langue.value = langue.value == 'ar' ? 'fr' : 'ar';
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('langue', langue.value);
  memoriserLangueDuCompte();
}

/// Garde la langue dans le compte, pour que le prochain code WhatsApp
/// arrive dans la même langue. Sans effet si on n'est pas connecté.
Future<void> memoriserLangueDuCompte() async {
  try {
    final auth = Supabase.instance.client.auth;
    if (auth.currentUser == null) return;
    if (auth.currentUser!.userMetadata?['langue'] == langue.value) return;
    await auth.updateUser(UserAttributes(data: {'langue': langue.value}));
  } catch (e) {
    debugPrint('memoriserLangueDuCompte : $e');
  }
}

/// Texte traduit dans la langue courante.
/// « {monnaie} » devient MRO ou MRU, selon le choix du boutiquier.
String t(String cle) => (_textes[cle]?[langue.value] ?? _textes[cle]?['fr'] ?? cle)
    .replaceAll('{monnaie}', monnaie.value.code);

/// Comme [t], pour un texte qui contient un nombre : « {n:jour} » devient
/// « يومين », « 3 أيام » ou « 11 يوماً ». « {n} » seul est le nombre tel quel.
String tn(String cle, int n) => t(cle).replaceAllMapped(
    RegExp(r'\{n(?::(\w+))?\}'), (m) => m[1] == null ? '$n' : _compter(m[1]!, n));

/// « Repris du cahier » est enregistré avec le crédit, dans la langue du moment :
/// il s'affiche dans la langue actuelle. Le reste est ce que le boutiquier a écrit.
String descriptionAffichee(String? description) {
  const cle = 'cahier_description';
  return _textes[cle]!.containsValue(description) ? t(cle) : description ?? '';
}

/// Le nombre et son nom accordé. En arabe : 1 et 2 s'écrivent sans chiffre, puis
/// pluriel de 3 à 10, singulier en -an de 11 à 99, singulier simple à 100, et ainsi
/// de suite selon les deux derniers chiffres (103 comme 3, 111 comme 11).
String _compter(String nom, int n) {
  if (langue.value != 'ar') {
    final (un, plusieurs) = _nomsFr[nom]!;
    return '$n ${n < 2 ? un : plusieurs}';
  }
  final f = _nomsAr[nom]!;
  if (n == 1) return f.un;
  if (n == 2) return f.deux;
  final reste = n % 100;
  return '$n ${reste >= 3 && reste <= 10 ? f.pluriel : reste >= 11 ? f.accusatif : f.simple}';
}

const _nomsFr = {
  'client_sujet': ('client', 'clients'),
};

/// Les noms en « _sujet » servent quand le nom est sujet : « deux » s'y écrit en -ان
/// (زبونان). Les autres servent après une préposition ou un nom : -ين (زبونين).
const _nomsAr = {
  'jour': (un: 'يوم واحد', deux: 'يومين', pluriel: 'أيام', accusatif: 'يوماً', simple: 'يوم'),
  'client': (
    un: 'زبون واحد', deux: 'زبونين', pluriel: 'زبائن', accusatif: 'زبوناً', simple: 'زبون', //
  ),
  'client_sujet': (
    un: 'زبون واحد', deux: 'زبونان', pluriel: 'زبائن', accusatif: 'زبوناً', simple: 'زبون', //
  ),
  'ligne': (un: 'سطر واحد', deux: 'سطرين', pluriel: 'أسطر', accusatif: 'سطراً', simple: 'سطر'),
  'operation': (
    un: 'عملية واحدة', deux: 'عمليتين', pluriel: 'عمليات', accusatif: 'عملية', simple: 'عملية', //
  ),
  'essai_sujet': (
    un: 'محاولة واحدة', deux: 'محاولتان', pluriel: 'محاولات', accusatif: 'محاولة', //
    simple: 'محاولة',
  ),
  'telephone': (
    un: 'هاتف واحد', deux: 'هاتفين', pluriel: 'هواتف', accusatif: 'هاتفاً', simple: 'هاتف', //
  ),
  'sms': (
    un: 'رسالة SMS واحدة', deux: 'رسالتي SMS', pluriel: 'رسائل SMS', //
    accusatif: 'رسالة SMS', simple: 'رسالة SMS',
  ),
};

const _textes = <String, Map<String, String>>{
  'app': {'fr': 'Carnet de crédit', 'ar': 'دفتر الديون'},
  'langue_autre': {'fr': 'عربي', 'ar': 'Français'},
  'par_beltech': {'fr': 'par BelTech', 'ar': 'من بلتك'},
  'parametres': {'fr': 'Paramètres', 'ar': 'الإعدادات'},
  'a_propos': {'fr': 'À propos', 'ar': 'حول التطبيق'},
  'a_propos_info': {
    'fr': 'Carnet est une application de BelTech, en Mauritanie.',
    'ar': 'كرنة تطبيق من شركة بلتك في موريتانيا.',
  },
  'confidentialite': {'fr': 'Confidentialité', 'ar': 'سياسة الخصوصية'},
  'suppression_compte': {'fr': 'Supprimer mon compte', 'ar': 'حذف حسابي'},
  'config_manquante': {
    'fr': 'Configuration manquante : lancez l\'appli avec --dart-define-from-file=env.json',
    'ar': 'الإعدادات ناقصة: شغّل التطبيق مع env.json',
  },
  // Connexion
  'telephone': {'fr': 'Numéro de téléphone', 'ar': 'رقم الهاتف'},
  'telephone_invalide': {'fr': 'Numéro à 8 chiffres', 'ar': 'رقم من 8 أرقام'},
  'telephone_invalide_pays': {
    'fr': 'Numéro incorrect. Vérifiez le numéro et le pays choisi (le drapeau).',
    'ar': 'الرقم غير صحيح. تحقق من الرقم ومن البلد المختار (العلم).',
  },
  'pays': {'fr': 'Pays', 'ar': 'البلد'},
  'choisir_pays': {'fr': 'Choisir le pays', 'ar': 'اختر البلد'},
  'chercher_pays': {'fr': 'Nom du pays ou indicatif', 'ar': 'اسم البلد أو رمزه'},
  'aucun_pays': {'fr': 'Aucun pays trouvé', 'ar': 'لم يتم العثور على أي بلد'},
  'recevoir_code': {'fr': 'Recevoir le code', 'ar': 'استلام الرمز'},
  'code_sms': {'fr': 'Code reçu par SMS', 'ar': 'الرمز المستلم عبر SMS'},
  'code_whatsapp': {'fr': 'Code reçu sur WhatsApp', 'ar': 'الرمز المستلم على واتساب'},
  'valider': {'fr': 'Valider', 'ar': 'تأكيد'},
  'changer_numero': {'fr': 'Changer de numéro', 'ar': 'تغيير الرقم'},
  'erreur_envoi_code': {
    'fr': 'Le code n\'a pas pu être envoyé. Vérifiez le réseau et le numéro, puis réessayez.',
    'ar': 'تعذر إرسال الرمز. تحقق من الشبكة والرقم ثم حاول مرة أخرى.',
  },
  'erreur_reseau': {
    'fr': 'Pas de réseau ou code incorrect. Réessayez.',
    'ar': 'لا توجد شبكة أو الرمز غير صحيح. حاول مرة أخرى.',
  },
  'premiere_connexion': {
    'fr': 'La première connexion demande du réseau. Ensuite, tout marche hors ligne.',
    'ar': 'أول دخول يحتاج إلى الإنترنت. بعد ذلك يعمل كل شيء بدون إنترنت.',
  },
  'chargement': {'fr': 'Chargement de votre carnet…', 'ar': 'جارٍ تحميل دفترك…'},
  // Boutiquier ou client ?
  'choix_titre': {'fr': 'Vous êtes…', 'ar': 'أنت…'},
  'choix_boutiquier': {'fr': 'Je suis boutiquier', 'ar': 'أنا صاحب دكان'},
  'choix_boutiquier_detail': {
    'fr': 'Je note les crédits de mes clients, seul ou avec un assistant.',
    'ar': 'أسجّل ديون زبائني، وحدي أو مع مساعد.',
  },
  'choix_client': {'fr': 'Je suis client', 'ar': 'أنا زبون'},
  'choix_client_detail': {
    'fr': 'Je veux voir ce que je dois dans chaque boutique.',
    'ar': 'أريد أن أرى ما عليّ في كل دكان.',
  },
  'choix_info': {
    'fr': 'Vous pourrez toujours utiliser les deux.',
    'ar': 'يمكنك دائماً استعمال الاثنين.',
  },
  // Boutique
  'creer_boutique': {'fr': 'Créer ma boutique', 'ar': 'إنشاء دكاني'},
  'nom_boutique': {'fr': 'Nom de la boutique', 'ar': 'اسم الدكان'},
  'creer': {'fr': 'Créer', 'ar': 'إنشاء'},
  'je_suis_assistant': {'fr': 'Je suis assistant d\'un boutiquier', 'ar': 'أنا مساعد لصاحب دكان'},
  'employe_info': {
    'fr': 'Vous êtes assistant ? Demandez au boutiquier de vous ajouter avec ce numéro, puis touchez «\u00A0Actualiser\u00A0». Si votre accès a été désactivé, seul le boutiquier peut le réactiver.',
    'ar': 'هل أنت مساعد؟ اطلب من صاحب الدكان إضافتك بهذا الرقم ثم اضغط «\u00A0تحديث\u00A0». إذا أُوقف حسابك فصاحب الدكان وحده يمكنه إعادة تفعيله.',
  },
  'actualiser': {'fr': 'Actualiser', 'ar': 'تحديث'},
  // Espace client
  'mes_dettes': {'fr': 'Ce que je dois', 'ar': 'ما عليّ من ديون'},
  'vous_devez': {'fr': 'Vous devez', 'ar': 'المبلغ الذي عليك'},
  'dans_n_boutiques': {'fr': 'dans {n} boutique(s)', 'ar': 'عدد الدكاكين: {n}'},
  'mis_a_jour_le': {'fr': 'Mis à jour le {date}', 'ar': 'آخر تحديث: {date}'},
  'aucune_dette': {
    'fr': 'Aucun crédit n\'est noté avec votre numéro. Si un boutiquier vous fait crédit, demandez-lui d\'ajouter votre numéro à votre fiche.',
    'ar': 'لا يوجد دين مسجل برقمك. إذا كان لك دين عند صاحب دكان، فاطلب منه إضافة رقمك إلى بطاقتك.',
  },
  'dettes_hors_ligne': {
    'fr': 'Mise à jour impossible. Vérifiez le réseau.',
    'ar': 'تعذر التحديث. تحقق من الشبكة.',
  },
  'aucun_paiement': {'fr': 'Aucun paiement noté', 'ar': 'لا توجد دفعة مسجلة'},
  'dernier_paiement_le': {'fr': 'Dernier paiement : {date}', 'ar': 'آخر دفعة: {date}'},
  'avance': {'fr': 'Avance', 'ar': 'رصيد لك'},
  'boutique_vous_doit': {'fr': 'La boutique vous doit', 'ar': 'المبلغ الذي لك عند الدكان'},
  'total_pris': {'fr': 'Pris à crédit', 'ar': 'مجموع الدين'},
  'total_paye': {'fr': 'Déjà payé', 'ar': 'المدفوع'},
  'dette_erreur_info': {
    'fr': 'Une erreur ? Voyez avec le boutiquier : lui seul peut corriger son carnet.',
    'ar': 'هناك خطأ؟ تواصل مع صاحب الدكان: هو وحده يمكنه تصحيح دفتره.',
  },
  // Accueil
  'total_du': {'fr': 'On vous doit', 'ar': 'المبلغ المستحق لك'},
  'clients_credit': {'fr': '{n:client_sujet} à crédit', 'ar': '{n:client_sujet} بالدين'},
  'rechercher': {'fr': 'Rechercher un client', 'ar': 'البحث عن زبون'},
  'aucun_resultat': {'fr': 'Aucun client trouvé.', 'ar': 'لم يُعثر على أي زبون.'},
  'ajouter_client': {'fr': 'Ajouter un client', 'ar': 'إضافة زبون'},
  'client': {'fr': 'Client', 'ar': 'زبون'},
  'nouveau_client': {'fr': 'Nouveau client', 'ar': 'زبون جديد'},
  'nom': {'fr': 'Nom', 'ar': 'الاسم'},
  'telephone_facultatif': {'fr': 'Téléphone (facultatif)', 'ar': 'الهاتف (اختياري)'},
  'telephone_client_info': {
    'fr': 'Vérifiez-le : avec ce numéro, le client voit ce qu\'il vous doit et est prévenu des nouveaux crédits.',
    'ar': 'تأكد منه: بهذا الرقم يرى الزبون ما عليه لك ويصله إشعار بكل دين جديد.',
  },
  'plafond': {'fr': 'Crédit maximum (facultatif, {monnaie})', 'ar': 'الحد الأقصى للدين (اختياري، {monnaie})'},
  'annuler': {'fr': 'Annuler', 'ar': 'إلغاء'},
  // Reprendre mon cahier
  // « \u00A0 » : espace insécable, un guillemet ne reste jamais seul en fin de ligne.
  'cahier': {'fr': 'Reprendre mon cahier', 'ar': 'نقل دفتري الورقي'},
  'cahier_intro': {
    'fr': 'Pour chaque client du cahier, dites ou tapez son nom et le total qu\'il doit. Par exemple : «\u00A0Ahmed\u00A03\u202F500\u00A0».',
    'ar': 'لكل زبون في الدفتر، قل أو اكتب اسمه ومجموع ما عليه. مثلاً: «\u00A0أحمد\u00A03500\u00A0».',
  },
  'cahier_garde': {
    'fr': 'Rien n\'est ajouté au carnet avant votre accord. La liste reste sur ce téléphone si vous arrêtez.',
    'ar': 'لا يُضاف شيء إلى دفترك قبل موافقتك. تبقى القائمة في هذا الهاتف إذا توقفت.',
  },
  'total_client': {'fr': 'Total ({monnaie})', 'ar': 'المجموع {monnaie}'},
  'ajouter_ligne': {'fr': 'Ajouter à la liste', 'ar': 'إضافة إلى القائمة'},
  'dicter': {'fr': 'Dicter', 'ar': 'تحدّث'},
  'dictee_ecoute': {'fr': 'J\'écoute…', 'ar': 'أستمع إليك…'},
  'dictee_nom_manque': {
    'fr': 'Le nom n\'a pas été compris. Dites-le ou tapez-le.',
    'ar': 'لم أفهم الاسم. قله أو اكتبه.',
  },
  'dictee_montant_manque': {
    'fr': 'Le montant n\'a pas été compris. Dites-le ou tapez-le.',
    'ar': 'لم أفهم المبلغ. قله أو اكتبه.',
  },
  'dictee_rien': {
    'fr': 'Rien compris. Réessayez, ou tapez au clavier.',
    'ar': 'لم أفهم شيئاً. حاول مرة أخرى أو اكتب.',
  },
  'dictee_reseau': {
    'fr': 'La dictée demande Internet sur ce téléphone. Tapez au clavier : cela marche sans réseau.',
    'ar': 'الإملاء الصوتي يحتاج إلى الإنترنت في هذا الهاتف. اكتب: الكتابة تعمل بدون شبكة.',
  },
  'dictee_micro': {
    'fr': 'Le micro est bloqué. Autorisez-le pour Carnet dans les réglages du téléphone, ou tapez au clavier.',
    'ar': 'الميكروفون محظور. اسمح به لكرنة في إعدادات الهاتف، أو اكتب.',
  },
  'dictee_indisponible': {
    'fr': 'La dictée n\'est pas disponible dans cette langue sur ce téléphone. Tapez au clavier.',
    'ar': 'الإملاء الصوتي غير متوفر بهذه اللغة في هذا الهاتف. اكتب بدلاً من ذلك.',
  },
  'comparez': {'fr': 'Est-ce comme dans le cahier ?', 'ar': 'هل هذا مثل ما في الدفتر؟'},
  'cest_bon': {'fr': 'C\'est bon', 'ar': 'صحيح'},
  'corriger': {'fr': 'Corriger', 'ar': 'تصحيح'},
  'redire': {'fr': 'Redire', 'ar': 'إعادة'},
  'quel_montant': {'fr': 'Quel est le bon montant ?', 'ar': 'ما المبلغ الصحيح؟'},
  'quel_nom': {'fr': 'Quel est le bon nom ?', 'ar': 'ما الاسم الصحيح؟'},
  'ligne_pas_finie': {
    'fr': '«\u00A0{nom}\u00A0» n\'est pas encore dans la liste. Complétez, ou effacez.',
    'ar': '«\u00A0{nom}\u00A0» ليس في القائمة بعد. أكمله أو امسحه.',
  },
  'effacer': {'fr': 'Effacer', 'ar': 'مسح'},
  'cahier_total': {'fr': '{n} client(s) · {montant}', 'ar': 'الزبائن: {n} · \u2066{montant}\u2069'},
  'ligne_ajoutee': {'fr': 'Ajouté : {nom}, {montant}', 'ar': 'أُضيف: {nom}، \u2066{montant}\u2069'},
  'modifier_ligne': {'fr': 'Corriger la ligne', 'ar': 'تصحيح السطر'},
  'retirer': {'fr': 'Retirer', 'ar': 'حذف'},
  'ligne_en_double': {
    'fr': 'Ce nom est deux fois dans la liste : vérifiez',
    'ar': 'هذا الاسم مكرر في القائمة: تحقق',
  },
  'deja_dans_carnet': {
    'fr': 'Déjà dans Carnet : touchez pour choisir',
    'ar': 'موجود في كرنة: اضغط للاختيار',
  },
  'choix_client_titre': {
    'fr': '{nom} est déjà dans Carnet. Est-ce la même personne ?',
    'ar': '{nom} موجود في كرنة. هل هو نفس الشخص؟',
  },
  'meme_client': {'fr': 'Oui, c\'est lui', 'ar': 'نعم، هو نفسه'},
  'meme_client_detail': {
    'fr': 'Il doit déjà {solde}. Avec le cahier : {total}.',
    'ar': 'عليه الآن \u2066{solde}\u2069. مع الدفتر: \u2066{total}\u2069.',
  },
  'autre_client': {'fr': 'Non, c\'est une autre personne', 'ar': 'لا، شخص آخر'},
  'autre_client_detail': {
    'fr': 'Un nouveau client sera créé avec le même nom.',
    'ar': 'سيُنشأ زبون جديد بنفس الاسم.',
  },
  'ajoute_a_existant': {
    'fr': 'S\'ajoute à ce qu\'il doit : {total} en tout',
    'ar': 'يُضاف إلى ما عليه: المجموع \u2066{total}\u2069',
  },
  'nouveau_meme_nom': {'fr': 'Nouveau client, même nom', 'ar': 'زبون جديد بنفس الاسم'},
  'cahier_valider': {'fr': 'Tout enregistrer ({n})', 'ar': 'حفظ الكل ({n})'},
  'cahier_reste_choix': {
    'fr': 'Encore {n} ligne(s) orange à choisir avant d\'enregistrer.',
    'ar': 'بقي عليك الاختيار في الأسطر البرتقالية ({n}) قبل الحفظ.',
  },
  'cahier_confirmer': {
    'fr': 'Enregistrer {n} ligne(s), {montant} en tout ?',
    'ar': 'حفظ {n:ligne}، بمجموع \u2066{montant}\u2069؟',
  },
  'cahier_confirmer_detail': {
    'fr': 'Avez-vous comparé la liste avec votre cahier ? Chaque total sera noté comme un crédit à la date d\'aujourd\'hui.',
    'ar': 'هل قارنت القائمة بدفترك الورقي؟ سيُسجَّل كل مجموع كدين بتاريخ اليوم.',
  },
  'cahier_verifier': {'fr': 'Je vérifie', 'ar': 'سأتحقق'},
  'cahier_fini': {'fr': '{n} ligne(s) ajoutée(s) à votre carnet.', 'ar': 'تمت إضافة {n:ligne} إلى دفترك.'},
  'cahier_erreur': {
    'fr': 'L\'enregistrement s\'est arrêté. Les lignes encore dans la liste ne sont pas dans le carnet : réessayez.',
    'ar': 'توقف الحفظ. الأسطر الباقية في القائمة لم تُضف إلى الدفتر: حاول مرة أخرى.',
  },
  'cahier_description': {'fr': 'Repris du cahier', 'ar': 'من الدفتر الورقي'},
  // Rappels au boutiquier
  'notifications': {'fr': 'Notifications', 'ar': 'الإشعارات'},
  'a_relancer': {'fr': '{n} client(s) à relancer', 'ar': '{n:client_sujet} بحاجة إلى تذكير'},
  'voir': {'fr': 'Voir', 'ar': 'عرض'},
  'tout_voir': {'fr': 'Tout voir', 'ar': 'عرض الكل'},
  'retard_apres': {'fr': 'Client en retard après', 'ar': 'الزبون متأخر بعد'},
  'n_jours': {'fr': '{n} jours', 'ar': '{n:jour}'},
  'retard_info': {
    'fr': 'Un client est en retard s\'il n\'a rien payé depuis ce nombre de jours. Il s\'affiche en rouge.',
    'ar': 'يكون الزبون متأخراً إذا لم يدفع شيئاً منذ هذا العدد من الأيام. يظهر باللون الأحمر.',
  },
  'rappel_quotidien': {'fr': 'Me rappeler chaque jour', 'ar': 'ذكّرني كل يوم'},
  'rappel_quotidien_info': {
    'fr': 'Une notification vous dit qui relancer. Rien si personne n\'est en retard.',
    'ar': 'إشعار يخبرك بمن يجب تذكيره. لا شيء إذا لم يتأخر أحد.',
  },
  'heure_rappel': {'fr': 'Heure du rappel', 'ar': 'وقت التذكير'},
  'notif_titre': {'fr': '{n} client(s) à relancer', 'ar': '{n:client_sujet} بحاجة إلى تذكير'},
  'notif_texte': {
    'fr': '{montant} en retard. Touchez pour envoyer les rappels.',
    'ar': '\u2066{montant}\u2069 متأخرة. اضغط لإرسال التذكيرات.',
  },
  'notif_canal': {'fr': 'Clients à relancer', 'ar': 'زبائن بحاجة إلى تذكير'},
  'notif_canal_info': {
    'fr': 'Rappel quotidien des clients en retard',
    'ar': 'تذكير يومي بالزبائن المتأخرين',
  },
  // Après un crédit ou un paiement
  'credit_note': {
    'fr': 'Crédit de {montant} noté pour {nom}.',
    'ar': 'تم تسجيل دين \u2066{montant}\u2069 على {nom}.',
  },
  'paiement_note': {
    'fr': 'Paiement de {montant} noté pour {nom}.',
    'ar': 'تم تسجيل دفعة \u2066{montant}\u2069 من {nom}.',
  },
  'credit_annule': {
    'fr': 'Crédit de {montant} annulé.',
    'ar': 'تم إلغاء دين \u2066{montant}\u2069.',
  },
  'paiement_annule': {
    'fr': 'Paiement de {montant} annulé.',
    'ar': 'تم إلغاء دفعة \u2066{montant}\u2069.',
  },
  'client_prevenu': {
    'fr': '{nom} sera prévenu(e) par Carnet.',
    'ar': 'سيصل إشعار إلى {nom} في كرنة.',
  },
  'prevenir_whatsapp': {'fr': 'Prévenir par WhatsApp', 'ar': 'إعلام عبر واتساب'},
  'proposer_whatsapp': {'fr': 'Proposer WhatsApp après un crédit', 'ar': 'اقتراح واتساب بعد تسجيل دين'},
  'proposer_whatsapp_info': {
    'fr': 'Si le client n\'est pas prévenu par Carnet, un bouton permet de lui écrire. Rien ne part sans vous.',
    'ar': 'إذا لم يصل إشعار كرنة إلى الزبون، يظهر زر لمراسلته. لا يُرسل شيء بدونك.',
  },
  'notif_credit': {'fr': 'Me prévenir quand un crédit est noté', 'ar': 'أعلمني عند تسجيل دين باسمي'},
  'notif_credit_info': {
    'fr': 'Une notification donne la boutique, le montant et la date.',
    'ar': 'إشعار يذكر الدكان والمبلغ والتاريخ.',
  },
  'notif_bloquees': {
    'fr': 'Les notifications de Carnet sont bloquées dans les réglages du téléphone. Autorisez-les pour être prévenu.',
    'ar': 'إشعارات كرنة محظورة في إعدادات الهاتف. اسمح بها ليصلك التنبيه.',
  },
  'notif_credit_canal': {'fr': 'Crédits à mon nom', 'ar': 'ديون باسمي'},
  'notif_credit_canal_info': {
    'fr': 'Quand un boutiquier note un crédit sur mon numéro',
    'ar': 'عندما يسجل صاحب دكان ديناً برقمي',
  },
  // Code PIN
  'pin_choisir': {'fr': 'Choisissez un code à 4 chiffres', 'ar': 'اختر رمزاً من 4 أرقام'},
  'pin_confirmer': {'fr': 'Retapez le code', 'ar': 'أعد كتابة الرمز'},
  'pin_entrer': {'fr': 'Entrez votre code', 'ar': 'أدخل رمزك'},
  'pin_info': {
    'fr': 'Ce code protège votre carnet si quelqu\'un prend votre téléphone.',
    'ar': 'هذا الرمز يحمي دفترك إذا أخذ أحد هاتفك.',
  },
  'pin_different': {
    'fr': 'Les deux codes sont différents. Recommencez.',
    'ar': 'الرمزان مختلفان. أعد المحاولة.',
  },
  'pin_faux': {
    'fr': 'Code incorrect. Encore {n} essai(s).',
    'ar': 'رمز غير صحيح. بقيت {n:essai_sujet}.',
  },
  'pin_oublie': {'fr': 'Code oublié ou autre numéro ?', 'ar': 'نسيت الرمز أو تريد رقماً آخر؟'},
  'pin_oublie_info': {
    'fr': 'Vous allez sortir de ce compte sur ce téléphone. Pour revenir, avec ce numéro ou un autre, il faudra un nouveau code WhatsApp, puis choisir un nouveau code à 4 chiffres.',
    'ar': 'ستخرج من هذا الحساب على هذا الهاتف. للعودة بهذا الرقم أو برقم آخر، ستحتاج إلى رمز واتساب جديد، ثم تختار رمزاً جديداً من 4 أرقام.',
  },
  'pin_reconnecter': {'fr': 'Me reconnecter', 'ar': 'إعادة الدخول'},
  'enregistrer': {'fr': 'Enregistrer', 'ar': 'حفظ'},
  'equipe': {'fr': 'Équipe', 'ar': 'الفريق'},
  'mon_numero': {'fr': 'Mon numéro', 'ar': 'رقمي'},
  'deconnexion': {'fr': 'Se déconnecter', 'ar': 'تسجيل الخروج'},
  'deconnexion_attente': {
    'fr': 'Des opérations ne sont pas encore envoyées. Si vous continuez maintenant, elles seront perdues.',
    'ar': 'بعض العمليات لم تُرسل بعد. إذا تابعت الآن ستضيع.',
  },
  'il_y_a_jours': {'fr': 'il y a {n} j', 'ar': 'منذ {n:jour}'},
  'aujourdhui': {'fr': 'aujourd\'hui', 'ar': 'اليوم'},
  'solde_nul': {'fr': 'soldé', 'ar': 'مسدد'},
  // Synchro
  'sync_ok': {'fr': 'Tout est sauvegardé', 'ar': 'كل شيء محفوظ'},
  'sync_attente': {'fr': '{n} en attente d\'envoi', 'ar': '{n} في انتظار الإرسال'},
  'sync_hors_ligne': {'fr': 'Hors ligne', 'ar': 'بدون اتصال'},
  'erreurs_sync': {
    'fr': '{n} opération(s) refusée(s) par le serveur',
    'ar': 'رفض الخادم {n:operation}',
  },
  'erreurs_voir': {'fr': 'Voir', 'ar': 'عرض'},
  'erreurs_titre': {'fr': 'Envois refusés par le serveur', 'ar': 'عمليات رفضها الخادم'},
  'erreurs_explication': {
    'fr': 'Ces opérations n\'ont pas été enregistrées et ont été retirées du téléphone. Notez-les à nouveau si elles sont justes.',
    'ar': 'هذه العمليات لم تُحفظ وأُزيلت من الهاتف. سجّلها من جديد إذا كانت صحيحة.',
  },
  'erreurs_compris': {'fr': 'J\'ai noté, effacer la liste', 'ar': 'فهمت، امسح القائمة'},
  'raison_droits': {
    'fr': 'accès refusé (compte désactivé ou action réservée au boutiquier)',
    'ar': 'تم رفض الوصول (حساب موقوف أو عملية خاصة بصاحب الدكان)',
  },
  'raison_conflit': {'fr': 'en conflit avec une donnée existante', 'ar': 'تتعارض مع بيانات موجودة'},
  'raison_donnee': {'fr': 'donnée refusée', 'ar': 'بيانات مرفوضة'},
  // Fiche client
  'solde': {'fr': 'Doit', 'ar': 'عليه'},
  'credit': {'fr': 'Crédit', 'ar': 'دين'},
  'paiement': {'fr': 'Paiement', 'ar': 'دفع'},
  'annulation': {'fr': 'Annulation', 'ar': 'إلغاء'},
  'annulee': {'fr': 'annulée', 'ar': 'ملغى'},
  'rappel_autre_langue': {
    'fr': 'Envoyer le rappel en arabe',
    'ar': 'إرسال التذكير بالفرنسية',
  },
  'rappel_whatsapp': {'fr': 'Rappel WhatsApp', 'ar': 'تذكير واتساب'},
  'pas_de_telephone': {
    'fr': 'Ajoutez le numéro du client pour lui envoyer un rappel.',
    'ar': 'أضف رقم الزبون لإرسال تذكير.',
  },
  'ajouter_numero': {'fr': 'Ajouter', 'ar': 'إضافة'},
  'whatsapp_impossible': {'fr': 'Impossible d\'ouvrir WhatsApp.', 'ar': 'تعذر فتح واتساب.'},
  'historique': {'fr': 'Historique', 'ar': 'السجل'},
  'aucune_operation': {'fr': 'Aucune opération.', 'ar': 'لا توجد عمليات.'},
  'date': {'fr': 'Date', 'ar': 'التاريخ'},
  'filtre_tout': {'fr': 'Tout', 'ar': 'الكل'},
  'filtre_a_regler': {'fr': 'À régler', 'ar': 'متبقي'},
  'filtre_paye': {'fr': 'Payé', 'ar': 'مدفوع'},
  'filtre_vide': {'fr': 'Rien ici.', 'ar': 'لا شيء هنا.'},
  'badge_paye': {'fr': 'payé', 'ar': 'مدفوع'},
  'paye_le': {'fr': 'payé le {date}', 'ar': 'دُفع في {date}'},
  'reste_montant': {'fr': 'reste {montant}', 'ar': 'المتبقي \u2066{montant}\u2069'},
  'choisir_credits': {'fr': 'Choisir les crédits payés', 'ar': 'اختيار الديون المدفوعة'},
  'cochez_credits': {
    'fr': 'Cochez les crédits à marquer comme payés.',
    'ar': 'حدّد الديون التي دفعها الزبون.',
  },
  'regler_coches': {'fr': 'Il a payé {montant}', 'ar': 'دفع \u2066{montant}\u2069'},
  'regler_titre': {
    'fr': '{n} crédit(s) payé(s) : {montant}',
    'ar': 'الديون المدفوعة ({n}): \u2066{montant}\u2069',
  },
  'marquer_paye': {'fr': 'Marquer comme payé', 'ar': 'تأكيد الدفع'},
  'annuler_ce_credit': {'fr': 'Annuler ce crédit', 'ar': 'إلغاء هذا الدين'},
  'annuler_ce_paiement': {'fr': 'Annuler ce paiement', 'ar': 'إلغاء هذه الدفعة'},
  'annuler_reglement': {'fr': 'Annuler ce paiement ?', 'ar': 'إلغاء هذه الدفعة؟'},
  'annuler_reglement_detail': {
    'fr': 'Le crédit sera de nouveau à régler.',
    'ar': 'سيصبح هذا الدين متبقياً من جديد.',
  },
  'annuler_operation': {'fr': 'Annuler cette opération ?', 'ar': 'إلغاء هذه العملية؟'},
  'annuler_operation_detail': {
    'fr': 'Une ligne d\'annulation sera ajoutée. L\'historique reste complet.',
    'ar': 'سيُضاف سطر إلغاء ويبقى السجل كاملاً.',
  },
  'confirmer_annulation': {'fr': 'Oui, annuler', 'ar': 'نعم، إلغاء'},
  'garder': {'fr': 'Garder', 'ar': 'إبقاء'},
  'seul_patron_annule': {
    'fr': 'Seul le boutiquier peut annuler une opération.',
    'ar': 'صاحب الدكان وحده يمكنه إلغاء عملية.',
  },
  'modifier_client': {'fr': 'Modifier le client', 'ar': 'تعديل الزبون'},
  'archiver': {'fr': 'Archiver', 'ar': 'أرشفة'},
  'archiver_titre': {'fr': 'Archiver {nom} ?', 'ar': 'أرشفة {nom}؟'},
  'archiver_detail': {
    'fr': 'Le client disparaîtra de la liste. Son historique est conservé.',
    'ar': 'سيختفي الزبون من القائمة. يبقى سجله محفوظاً.',
  },
  'archiver_solde_du': {
    'fr': 'Impossible d\'archiver : ce client doit encore {montant}. Notez son paiement d\'abord.',
    'ar': 'لا يمكن الأرشفة: على هذا الزبون \u2066{montant}\u2069. سجّل ما دفعه أولاً.',
  },
  'archiver_solde_negatif': {
    'fr': 'Impossible d\'archiver : la boutique doit encore {montant} à ce client.',
    'ar': 'لا يمكن الأرشفة: على الدكان \u2066{montant}\u2069 لهذا الزبون.',
  },
  // Saisie
  'montant': {'fr': 'Montant ({monnaie})', 'ar': 'المبلغ ({monnaie})'},
  'montant_finit_0': {
    'fr': 'En MRO, le montant doit finir par 0 (par exemple 1 500).',
    'ar': 'بـ MRO، يجب أن ينتهي المبلغ بصفر (مثلاً \u20661 500\u2069).',
  },
  'monnaie': {'fr': 'Monnaie', 'ar': 'العملة'},
  'monnaie_info': {
    'fr': '10 MRO = 1 MRU. Les montants déjà notés sont convertis.',
    'ar': '\u206610 MRO = 1 MRU\u2069. تُحوَّل المبالغ المسجلة من قبل.',
  },
  'description': {'fr': 'Ce qu\'il a pris (facultatif)', 'ar': 'ما أخذه (اختياري)'},
  'moyen': {'fr': 'Moyen de paiement', 'ar': 'طريقة الدفع'},
  'especes': {'fr': 'Espèces', 'ar': 'نقداً'},
  'bankily': {'fr': 'Bankily', 'ar': 'بنكيلي'},
  'masrvi': {'fr': 'Masrvi', 'ar': 'مصرفي'},
  'sedad': {'fr': 'Sedad', 'ar': 'سداد'},
  'tout_paye': {'fr': 'Tout payé', 'ar': 'دفع الكل'},
  'noter_credit': {'fr': 'Noter le crédit', 'ar': 'تسجيل الدين'},
  'noter_paiement': {'fr': 'Noter le paiement', 'ar': 'تسجيل الدفعة'},
  'plafond_depasse': {
    'fr': 'Attention : ce crédit dépasse le plafond du client.',
    'ar': 'تنبيه: هذا الدين يتجاوز الحد المسموح للزبون.',
  },
  'paiement_superieur': {
    'fr': 'Le paiement est plus grand que ce qu\'il doit.',
    'ar': 'المبلغ المدفوع أكبر مما عليه.',
  },
  // Équipe
  'ajouter_employe': {'fr': 'Ajouter un assistant', 'ar': 'إضافة مساعد'},
  'patron': {'fr': 'Boutiquier', 'ar': 'صاحب الدكان'},
  'employe': {'fr': 'Assistant', 'ar': 'مساعد'},
  'en_attente_connexion': {'fr': 'pas encore connecté', 'ar': 'لم يدخل بعد'},
  'actif': {'fr': 'actif', 'ar': 'مفعّل'},
  'inactif': {'fr': 'désactivé', 'ar': 'غير مفعّل'},
  'desactiver_titre': {'fr': 'Désactiver {nom} ?', 'ar': 'إيقاف حساب {nom}؟'},
  'desactiver_detail': {
    'fr': 'Il ne pourra plus voir ni noter les crédits de la boutique dès que son téléphone se connecte. Vous pourrez le réactiver à tout moment.',
    'ar': 'لن يستطيع رؤية ديون الدكان ولا تسجيلها بمجرد اتصال هاتفه بالإنترنت. يمكنك إعادة تفعيله في أي وقت.',
  },
  'desactiver': {'fr': 'Désactiver', 'ar': 'إيقاف'},
  'reactiver_titre': {'fr': 'Réactiver {nom} ?', 'ar': 'إعادة تفعيل حساب {nom}؟'},
  'reactiver_detail': {
    'fr': 'Il retrouvera l\'accès à tous les clients et crédits de la boutique.',
    'ar': 'سيستعيد الوصول إلى كل زبائن الدكان وديونهم.',
  },
  'reactiver': {'fr': 'Réactiver', 'ar': 'إعادة التفعيل'},
  'employe_explication': {
    'fr': 'L\'assistant installe l\'appli et se connecte avec ce numéro. Il voit tous les clients et leur historique, note des crédits et des paiements, ajoute des clients et envoie des rappels. Seul le boutiquier peut annuler une opération.',
    'ar': 'يثبت المساعد التطبيق ويدخل بهذا الرقم. يرى كل الزبائن وسجلهم، ويسجل الديون والمدفوعات، ويضيف زبائن ويرسل تذكيرات. صاحب الدكان وحده يمكنه إلغاء عملية.',
  },
  // Abonnement
  'abonnement': {'fr': 'Mon abonnement', 'ar': 'اشتراكي'},
  'formule_gratuit': {'fr': 'Gratuit', 'ar': 'مجاني'},
  'formule_pro': {'fr': 'Pro', 'ar': 'برو'},
  'formule_commercant': {'fr': 'Commerçant', 'ar': 'تاجر'},
  'formule_actuelle': {'fr': 'Votre formule', 'ar': 'باقتك الحالية'},
  'valable_jusqu': {'fr': 'Valable jusqu\'au {date}', 'ar': 'صالحة حتى {date}'},
  'sans_fin': {'fr': 'Sans date de fin', 'ar': 'بدون تاريخ انتهاء'},
  'formule_grace': {
    'fr': 'Terminée le {date}. Elle reste active encore {n} jour(s) : saisissez un nouveau code.',
    'ar': 'انتهت في {date}. تبقى مفعّلة لمدة {n:jour}: أدخل رمزاً جديداً.',
  },
  'formule_expiree': {
    'fr': 'Votre formule {formule} s\'est terminée le {date}. Vous êtes revenu à Gratuit. Rien n\'est effacé.',
    'ar': 'انتهت باقة {formule} في {date}. عدت إلى المجانية. لم يُحذف شيء.',
  },
  'bandeau_fin_proche': {
    'fr': 'Votre formule {formule} se termine dans {n} jour(s)',
    'ar': 'باقة {formule} تنتهي بعد {n:jour}',
  },
  'bandeau_grace': {
    'fr': 'Formule {formule} terminée : encore {n} jour(s) pour la renouveler',
    'ar': 'انتهت باقة {formule}: جدّدها خلال {n:jour}',
  },
  'bandeau_limite_proche': {
    'fr': '{n} clients sur {max} avec la formule Gratuit',
    'ar': '{n:client_sujet} من أصل {max} في الباقة المجانية',
  },
  'lancement': {'fr': 'Lancement gratuit', 'ar': 'إطلاق مجاني'},
  'lancement_info': {
    'fr': 'Pendant le lancement, tout est offert : clients illimités et jusqu\'à {n} téléphones.',
    'ar': 'خلال فترة الإطلاق كل شيء مجاني: زبائن بلا حدود وحتى {n:telephone}.',
  },
  'lancement_jusqu': {'fr': 'Offert jusqu\'au {date}.', 'ar': 'مجاني حتى {date}.'},
  'lancement_apres': {
    'fr': 'Après le lancement, ces formules s\'appliqueront :',
    'ar': 'بعد الإطلاق ستُطبق هذه الباقات:',
  },
  'utilisation': {'fr': 'Utilisation', 'ar': 'الاستخدام'},
  'clients_utilises': {'fr': 'Clients', 'ar': 'الزبائن'},
  'telephones_utilises': {'fr': 'Téléphones', 'ar': 'الهواتف'},
  'sms_restants': {'fr': 'SMS restants', 'ar': 'رسائل SMS المتبقية'},
  'illimite': {'fr': 'illimité', 'ar': 'غير محدود'},
  'les_formules': {'fr': 'Les formules', 'ar': 'الباقات'},
  'f_clients_max': {'fr': 'Jusqu\'à {n} clients', 'ar': 'حتى {n:client}'},
  'f_clients_illimites': {'fr': 'Clients illimités', 'ar': 'زبائن بلا حدود'},
  'f_telephones_1': {'fr': '1 téléphone', 'ar': 'هاتف واحد'},
  'f_telephones_n': {
    'fr': '{n} téléphones (vous et {m} assistant(s))',
    'ar': 'عدد الهواتف: {n} (أنت ومساعدوك)',
  },
  'f_rappels_manuels': {
    'fr': 'Rappels WhatsApp depuis votre téléphone',
    'ar': 'تذكيرات واتساب من هاتفك',
  },
  'f_rappels_auto': {
    'fr': '{n} rappels WhatsApp automatiques par mois (bientôt)',
    'ar': 'تذكيرات واتساب تلقائية: {n} في الشهر (قريباً)',
  },
  'f_pdf': {'fr': 'Rapports et export PDF (bientôt)', 'ar': 'تقارير وتصدير PDF (قريباً)'},
  'f_multi': {'fr': 'Plusieurs boutiques (bientôt)', 'ar': 'عدة دكاكين (قريباً)'},
  'f_sauvegarde': {'fr': 'Sauvegarde en ligne', 'ar': 'حفظ على الإنترنت'},
  'comment_passer': {
    'fr': 'Pour passer à Pro ou Commerçant, demandez un code d\'activation à BelTech ou à un agent, puis saisissez-le ici.',
    'ar': 'للانتقال إلى برو أو تاجر، اطلب رمز تفعيل من بلتك أو من وكيل، ثم أدخله هنا.',
  },
  'j_ai_un_code': {'fr': 'J\'ai un code d\'activation', 'ar': 'لدي رمز تفعيل'},
  'code_activation': {'fr': 'Code d\'activation', 'ar': 'رمز التفعيل'},
  'code_info': {
    'fr': 'Une connexion internet est nécessaire.',
    'ar': 'يلزم اتصال بالإنترنت.',
  },
  'activer': {'fr': 'Activer', 'ar': 'تفعيل'},
  'seul_patron_code': {
    'fr': 'Seul le boutiquier peut saisir un code d\'activation.',
    'ar': 'صاحب الدكان وحده يمكنه إدخال رمز التفعيل.',
  },
  'code_ok_formule': {
    'fr': 'Formule {formule} activée jusqu\'au {date}.',
    'ar': 'تم تفعيل باقة {formule} حتى {date}.',
  },
  'code_ok_sms': {'fr': '{n} SMS ajoutés.', 'ar': 'تمت إضافة {n:sms}.'},
  'code_invalide': {
    'fr': 'Ce code n\'existe pas. Vérifiez les lettres et les chiffres.',
    'ar': 'هذا الرمز غير موجود. تحقق من الحروف والأرقام.',
  },
  'code_deja_utilise': {'fr': 'Ce code a déjà été utilisé.', 'ar': 'هذا الرمز استُعمل من قبل.'},
  'code_trop_essais': {
    'fr': 'Trop d\'essais. Réessayez dans une heure.',
    'ar': 'محاولات كثيرة. حاول بعد ساعة.',
  },
  'code_reseau': {
    'fr': 'Pas de connexion internet. Réessayez quand le réseau revient.',
    'ar': 'لا يوجد اتصال بالإنترنت. حاول عند عودة الشبكة.',
  },
  'limite_clients': {
    'fr': 'La formule Gratuit permet {n} clients. Passez à Pro pour en ajouter d\'autres. Vos clients actuels restent tous visibles.',
    'ar': 'الباقة المجانية تسمح بإضافة {n:client}. انتقل إلى برو لإضافة المزيد. يبقى كل زبائنك الحاليين ظاهرين.',
  },
  'limite_telephones': {
    'fr': 'Votre formule permet {n} téléphone(s) actif(s). Passez à une formule supérieure pour ajouter un assistant.',
    'ar': 'عدد الهواتف المسموح بها في باقتك: {n}. انتقل إلى باقة أعلى لإضافة مساعد.',
  },
  // Versions iPhone : sans invitation à changer de formule (règle Apple 3.1.1).
  'limite_clients_simple': {
    'fr': 'Vous avez atteint la limite de {n} clients. Vos clients actuels restent tous visibles.',
    'ar': 'لقد بلغت الحد الأقصى لعدد الزبائن ({n}). يبقى كل زبائنك الحاليين ظاهرين.',
  },
  'limite_telephones_simple': {
    'fr': 'Vous avez atteint la limite de {n} téléphone(s) actif(s).',
    'ar': 'لقد بلغت الحد الأقصى لعدد الهواتف المفعّلة ({n}).',
  },
  'limite_titre': {'fr': 'Limite atteinte', 'ar': 'تم بلوغ الحد'},
  'voir_abonnement': {'fr': 'Voir mon abonnement', 'ar': 'عرض اشتراكي'},
  'fermer': {'fr': 'Fermer', 'ar': 'إغلاق'},
  'raison_limite': {
    'fr': 'limite de la formule atteinte (voir Mon abonnement)',
    'ar': 'تم بلوغ حد الباقة (انظر اشتراكي)',
  },
  'supprimer_compte': {'fr': 'Supprimer mon compte', 'ar': 'حذف حسابي'},
  'continuer': {'fr': 'Continuer', 'ar': 'متابعة'},
  'supprimer_compte_patron': {
    'fr': 'Votre boutique et tout son carnet (clients, crédits, paiements, équipe) disparaîtront pour tout le monde, y compris sur les téléphones de vos assistants.\n\nVous avez 30 jours pour tout récupérer, en vous reconnectant avec votre numéro. Ensuite, les noms, numéros et notes seront effacés pour toujours. Seuls des totaux anonymes seront gardés (montants et dates).',
    'ar': 'سيختفي دكانك وكل دفتره (الزبائن، الديون، الدفعات، الفريق) عند الجميع، بما في ذلك هواتف مساعديك.\n\nلديك 30 يوماً لاسترجاع كل شيء بالدخول من جديد برقمك. بعد ذلك تُمحى الأسماء والأرقام والملاحظات نهائياً، ولا تبقى إلا مجاميع بدون أسماء (مبالغ وتواريخ).',
  },
  'supprimer_compte_assistant': {
    'fr': 'Vous n\'aurez plus accès à la boutique. Les opérations que vous avez notées restent dans le carnet de la boutique.\n\nVous avez 30 jours pour récupérer votre compte, en vous reconnectant avec votre numéro. Ensuite, il sera effacé pour toujours.',
    'ar': 'لن تتمكن من دخول الدكان. العمليات التي سجّلتها تبقى في دفتر الدكان.\n\nلديك 30 يوماً لاسترجاع حسابك بالدخول من جديد برقمك. بعد ذلك يُمحى نهائياً.',
  },
  'supprimer_compte_client': {
    'fr': 'Vous ne verrez plus vos dettes ici. Ce que les boutiquiers ont noté reste dans leur carnet : supprimer le compte n\'efface pas une dette.\n\nVous avez 30 jours pour récupérer votre compte, en vous reconnectant avec votre numéro. Ensuite, il sera effacé pour toujours.',
    'ar': 'لن ترى ديونك هنا. ما سجّله أصحاب الدكاكين يبقى في دفاترهم: حذف الحساب لا يمحو الدين.\n\nلديك 30 يوماً لاسترجاع حسابك بالدخول من جديد برقمك. بعد ذلك يُمحى نهائياً.',
  },
  'supprimer_compte_dernier': {
    'fr': 'Dernière confirmation : supprimer votre compte ? Il faut du réseau.',
    'ar': 'تأكيد أخير: هل تريد حذف حسابك؟ يلزم الاتصال بالشبكة.',
  },
  'supprimer_compte_attente': {
    'fr': 'Des opérations ne sont pas encore envoyées : elles seront perdues, même si vous récupérez le compte. Attendez que tout soit sauvegardé, ou supprimez quand même.',
    'ar': 'بعض العمليات لم تُرسل بعد: ستضيع حتى لو استرجعت الحساب. انتظر حتى يُحفظ كل شيء، أو احذف رغم ذلك.',
  },
  'supprimer_compte_erreur': {
    'fr': 'La suppression a échoué. Vérifiez le réseau et réessayez.',
    'ar': 'تعذّر الحذف. تحقق من الشبكة وحاول مرة أخرى.',
  },
  'compte_supprime_titre': {'fr': 'Votre compte est supprimé', 'ar': 'حسابك محذوف'},
  'compte_supprime_info': {
    'fr': 'Vous pouvez encore tout récupérer. Sans action de votre part, il sera effacé pour toujours à partir du {date}.',
    'ar': 'ما زال بإمكانك استرجاع كل شيء. إذا لم تفعل شيئاً، سيُمحى نهائياً ابتداءً من {date}.',
  },
  'recuperer_compte': {'fr': 'Récupérer mon compte', 'ar': 'استرجاع حسابي'},
  'laisser_supprime': {'fr': 'Non, laisser supprimé', 'ar': 'لا، اتركه محذوفاً'},
  'recuperer_compte_erreur': {
    'fr': 'Votre compte n\'a pas pu être récupéré. Vérifiez le réseau et réessayez.',
    'ar': 'تعذّر استرجاع حسابك. تحقق من الشبكة وحاول مرة أخرى.',
  },
};

/// Message de rappel WhatsApp dans la langue choisie.
String messageRappel({
  required String langueMessage,
  required String client,
  required String boutique,
  required String montant,
}) {
  if (langueMessage == 'fr') {
    return 'Bonjour $client, petit rappel de $boutique : il reste $montant à régler. '
        'Vous pouvez payer en espèces à la boutique ou par Bankily, Masrvi ou Sedad. Merci !';
  }
  return 'السلام عليكم $client، تذكير من $boutique: المبلغ المتبقي \u2066$montant\u2069. '
      'يمكنك الدفع نقداً في الدكان أو عبر بنكيلي أو مصرفي أو سداد. شكراً!';
}

/// Message WhatsApp qui annonce au client un crédit qui vient d'être noté.
/// [description] : ce que le client a pris, si le boutiquier l'a écrit.
/// Il informe, sans rien réclamer : pour demander l'argent, il y a [messageRappel].
String messageCredit({
  required String langueMessage,
  required String client,
  required String boutique,
  required String montant,
  required String date,
  String description = '',
}) {
  if (langueMessage == 'fr') {
    final detail = description.isEmpty ? ' ' : '\nDétail : $description\n';
    return 'Bonjour $client, $boutique a noté un crédit de $montant à votre nom le $date.$detail'
        'C\'est juste pour votre information. Merci !';
  }
  final detail = description.isEmpty ? ' ' : '\nالتفاصيل: $description\n';
  return 'السلام عليكم $client، سجّل $boutique ديناً باسمك بمبلغ \u2066$montant\u2069 بتاريخ $date.$detail'
      'هذه الرسالة للعلم فقط. شكراً!';
}

/// Reconstruit tous les widgets sous [context] (écrans empilés compris), sans
/// perdre leur état. Sert au changement de langue : t() n'est pas un
/// InheritedWidget, donc un écran qui ne se reconstruit pas de lui-même
/// garderait ses textes dans l'ancienne langue.
void reconstruireTout(BuildContext context) {
  void marquer(Element e) {
    e.markNeedsBuild();
    e.visitChildren(marquer);
  }

  (context as Element).visitChildren(marquer);
}
