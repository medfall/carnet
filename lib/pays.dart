/// Pays et indicatifs téléphoniques, pour le choix du pays à la connexion.
/// Noms : Unicode CLDR. Indicatifs : libphonenumber.
library;

class Pays {
  const Pays(this.code, this.indicatif, this.fr, this.ar);

  /// Code ISO à deux lettres, par exemple « MR ».
  final String code;

  /// Indicatif sans « + », par exemple « 222 ».
  final String indicatif;
  final String fr;
  final String ar;

  /// Drapeau en emoji : dessiné par le téléphone, aucune image à embarquer.
  String get drapeau =>
      String.fromCharCodes([for (final lettre in code.codeUnits) 0x1F1E6 + lettre - 0x41]);

  String nom(String langue) => langue == 'ar' ? ar : fr;
}

const mauritanie = Pays('MR', '222', 'Mauritanie', 'موريتانيا');

/// Proposés en haut de la liste : Mauritanie, voisins et pays de la diaspora.
const paysFrequents = ['MR', 'SN', 'ML', 'MA', 'DZ', 'FR', 'ES', 'US'];

/// Pays retenu quand plusieurs partagent un indicatif et qu'il est tapé à la main.
const _principaux = {'AU', 'CW', 'FI', 'GB', 'GP', 'IT', 'MA', 'NO', 'RE', 'RU', 'US'};

/// Pays dont l'indicatif est tapé au début de [saisie] (« +33… » ou « 0033… »),
/// ou null. [actuel] est gardé s'il a cet indicatif (Canada et États-Unis : +1).
Pays? paysDeLaSaisie(String saisie, {required Pays actuel}) {
  final chiffres = _apresPlus(saisie);
  if (chiffres == null) return null;
  // Aucun indicatif n'est le début d'un autre : le premier trouvé est le bon.
  final trouves = tousLesPays.where((p) => chiffres.startsWith(p.indicatif)).toList();
  if (trouves.isEmpty) return null;
  if (trouves.any((p) => p.code == actuel.code)) return actuel;
  return trouves.firstWhere((p) => _principaux.contains(p.code), orElse: () => trouves.first);
}

/// « +33 6 12 » -> « 6 12 » : le numéro sans l'indicatif de [pays] tapé devant.
String sansIndicatif(String saisie, Pays pays) {
  final motif = pays.indicatif.split('').join(r'\D*');
  return saisie.replaceFirst(RegExp('^\\D*(?:0\\D*0\\D*)?$motif'), '').trimLeft();
}

String? _apresPlus(String saisie) {
  final s = saisie.replaceAll(RegExp(r'[^\d+]'), '');
  if (s.startsWith('+')) return s.substring(1).replaceAll('+', '');
  if (s.startsWith('00')) return s.substring(2);
  return null;
}

/// Pays dont le nom (français ou arabe) ou l'indicatif correspond à [recherche],
/// dans l'ordre alphabétique de la [langue].
List<Pays> chercherPays(String recherche, String langue) {
  final texte = _simplifier(recherche);
  final chiffres = recherche.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp('^00'), '');
  return tousLesPays
      .where((p) =>
          texte.isEmpty ||
          (chiffres.isNotEmpty
              ? p.indicatif.startsWith(chiffres)
              : _simplifier(p.fr).contains(texte) || _simplifier(p.ar).contains(texte)))
      .toList()
    ..sort((a, b) => _simplifier(a.nom(langue)).compareTo(_simplifier(b.nom(langue))));
}

/// Sans accents, majuscules, tirets ni variantes de lettres arabes.
String _simplifier(String s) {
  const accents = {
    'à': 'a', 'â': 'a', 'ã': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
    'î': 'i', 'ï': 'i', 'ô': 'o', 'û': 'u', 'ù': 'u', 'ü': 'u',
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ة': 'ه', 'ى': 'ي', 'ُ': '',
  };
  final b = StringBuffer();
  for (final lettre in s.trim().toLowerCase().split('')) {
    b.write(accents[lettre] ?? lettre);
  }
  return b.toString().replaceAll(RegExp(r"[-’'\s]+"), ' ');
}

const tousLesPays = [
  Pays('AD', '376', 'Andorre', 'أندورا'),
  Pays('AE', '971', 'Émirats arabes unis', 'الإمارات العربية المتحدة'),
  Pays('AF', '93', 'Afghanistan', 'أفغانستان'),
  Pays('AG', '1', 'Antigua-et-Barbuda', 'أنتيغوا وبربودا'),
  Pays('AI', '1', 'Anguilla', 'أنغويلا'),
  Pays('AL', '355', 'Albanie', 'ألبانيا'),
  Pays('AM', '374', 'Arménie', 'أرمينيا'),
  Pays('AO', '244', 'Angola', 'أنغولا'),
  Pays('AR', '54', 'Argentine', 'الأرجنتين'),
  Pays('AS', '1', 'Samoa américaines', 'ساموا الأمريكية'),
  Pays('AT', '43', 'Autriche', 'النمسا'),
  Pays('AU', '61', 'Australie', 'أستراليا'),
  Pays('AW', '297', 'Aruba', 'أروبا'),
  Pays('AX', '358', 'Îles Åland', 'جزر آلاند'),
  Pays('AZ', '994', 'Azerbaïdjan', 'أذربيجان'),
  Pays('BA', '387', 'Bosnie-Herzégovine', 'البوسنة والهرسك'),
  Pays('BB', '1', 'Barbade', 'بربادوس'),
  Pays('BD', '880', 'Bangladesh', 'بنغلاديش'),
  Pays('BE', '32', 'Belgique', 'بلجيكا'),
  Pays('BF', '226', 'Burkina Faso', 'بوركينا فاسو'),
  Pays('BG', '359', 'Bulgarie', 'بلغاريا'),
  Pays('BH', '973', 'Bahreïn', 'البحرين'),
  Pays('BI', '257', 'Burundi', 'بوروندي'),
  Pays('BJ', '229', 'Bénin', 'بنين'),
  Pays('BL', '590', 'Saint-Barthélemy', 'سان بارتليمي'),
  Pays('BM', '1', 'Bermudes', 'برمودا'),
  Pays('BN', '673', 'Brunei', 'بروناي'),
  Pays('BO', '591', 'Bolivie', 'بوليفيا'),
  Pays('BQ', '599', 'Pays-Bas caribéens', 'هولندا الكاريبية'),
  Pays('BR', '55', 'Brésil', 'البرازيل'),
  Pays('BS', '1', 'Bahamas', 'جزر البهاما'),
  Pays('BT', '975', 'Bhoutan', 'بوتان'),
  Pays('BW', '267', 'Botswana', 'بوتسوانا'),
  Pays('BY', '375', 'Biélorussie', 'بيلاروس'),
  Pays('BZ', '501', 'Belize', 'بليز'),
  Pays('CA', '1', 'Canada', 'كندا'),
  Pays('CC', '61', 'Îles Cocos', 'جزر كوكوس'),
  Pays('CD', '243', 'Congo-Kinshasa', 'الكونغو - كينشاسا'),
  Pays('CF', '236', 'République centrafricaine', 'جمهورية أفريقيا الوسطى'),
  Pays('CG', '242', 'Congo-Brazzaville', 'الكونغو - برازافيل'),
  Pays('CH', '41', 'Suisse', 'سويسرا'),
  Pays('CI', '225', 'Côte d’Ivoire', 'ساحل العاج'),
  Pays('CK', '682', 'Îles Cook', 'جزر كوك'),
  Pays('CL', '56', 'Chili', 'تشيلي'),
  Pays('CM', '237', 'Cameroun', 'الكاميرون'),
  Pays('CN', '86', 'Chine', 'الصين'),
  Pays('CO', '57', 'Colombie', 'كولومبيا'),
  Pays('CR', '506', 'Costa Rica', 'كوستاريكا'),
  Pays('CU', '53', 'Cuba', 'كوبا'),
  Pays('CV', '238', 'Cap-Vert', 'الرأس الأخضر'),
  Pays('CW', '599', 'Curaçao', 'كوراساو'),
  Pays('CX', '61', 'Île Christmas', 'جزيرة كريسماس'),
  Pays('CY', '357', 'Chypre', 'قبرص'),
  Pays('CZ', '420', 'Tchéquie', 'التشيك'),
  Pays('DE', '49', 'Allemagne', 'ألمانيا'),
  Pays('DJ', '253', 'Djibouti', 'جيبوتي'),
  Pays('DK', '45', 'Danemark', 'الدانمرك'),
  Pays('DM', '1', 'Dominique', 'دومينيكا'),
  Pays('DO', '1', 'République dominicaine', 'جمهورية الدومينيكان'),
  Pays('DZ', '213', 'Algérie', 'الجزائر'),
  Pays('EC', '593', 'Équateur', 'الإكوادور'),
  Pays('EE', '372', 'Estonie', 'إستونيا'),
  Pays('EG', '20', 'Égypte', 'مصر'),
  Pays('EH', '212', 'Sahara occidental', 'الصحراء الغربية'),
  Pays('ER', '291', 'Érythrée', 'إريتريا'),
  Pays('ES', '34', 'Espagne', 'إسبانيا'),
  Pays('ET', '251', 'Éthiopie', 'إثيوبيا'),
  Pays('FI', '358', 'Finlande', 'فنلندا'),
  Pays('FJ', '679', 'Fidji', 'فيجي'),
  Pays('FK', '500', 'Îles Malouines', 'جزر فوكلاند'),
  Pays('FM', '691', 'Micronésie', 'ميكرونيزيا'),
  Pays('FO', '298', 'Îles Féroé', 'جزر فارو'),
  Pays('FR', '33', 'France', 'فرنسا'),
  Pays('GA', '241', 'Gabon', 'الغابون'),
  Pays('GB', '44', 'Royaume-Uni', 'المملكة المتحدة'),
  Pays('GD', '1', 'Grenade', 'غرينادا'),
  Pays('GE', '995', 'Géorgie', 'جورجيا'),
  Pays('GF', '594', 'Guyane française', 'غويانا الفرنسية'),
  Pays('GG', '44', 'Guernesey', 'غيرنزي'),
  Pays('GH', '233', 'Ghana', 'غانا'),
  Pays('GI', '350', 'Gibraltar', 'جبل طارق'),
  Pays('GL', '299', 'Groenland', 'غرينلاند'),
  Pays('GM', '220', 'Gambie', 'غامبيا'),
  Pays('GN', '224', 'Guinée', 'غينيا'),
  Pays('GP', '590', 'Guadeloupe', 'غوادلوب'),
  Pays('GQ', '240', 'Guinée équatoriale', 'غينيا الاستوائية'),
  Pays('GR', '30', 'Grèce', 'اليونان'),
  Pays('GT', '502', 'Guatemala', 'غواتيمالا'),
  Pays('GU', '1', 'Guam', 'غوام'),
  Pays('GW', '245', 'Guinée-Bissau', 'غينيا بيساو'),
  Pays('GY', '592', 'Guyana', 'غيانا'),
  Pays('HK', '852', 'Hong Kong', 'هونغ كونغ'),
  Pays('HN', '504', 'Honduras', 'هندوراس'),
  Pays('HR', '385', 'Croatie', 'كرواتيا'),
  Pays('HT', '509', 'Haïti', 'هايتي'),
  Pays('HU', '36', 'Hongrie', 'هنغاريا'),
  Pays('ID', '62', 'Indonésie', 'إندونيسيا'),
  Pays('IE', '353', 'Irlande', 'أيرلندا'),
  Pays('IL', '972', 'Israël', 'إسرائيل'),
  Pays('IM', '44', 'Île de Man', 'جزيرة مان'),
  Pays('IN', '91', 'Inde', 'الهند'),
  Pays('IO', '246', 'Territoire britannique de l’océan Indien', 'الإقليم البريطاني في المحيط الهندي'),
  Pays('IQ', '964', 'Irak', 'العراق'),
  Pays('IR', '98', 'Iran', 'إيران'),
  Pays('IS', '354', 'Islande', 'آيسلندا'),
  Pays('IT', '39', 'Italie', 'إيطاليا'),
  Pays('JE', '44', 'Jersey', 'جيرسي'),
  Pays('JM', '1', 'Jamaïque', 'جامايكا'),
  Pays('JO', '962', 'Jordanie', 'الأردن'),
  Pays('JP', '81', 'Japon', 'اليابان'),
  Pays('KE', '254', 'Kenya', 'كينيا'),
  Pays('KG', '996', 'Kirghizstan', 'قيرغيزستان'),
  Pays('KH', '855', 'Cambodge', 'كمبوديا'),
  Pays('KI', '686', 'Kiribati', 'كيريباتي'),
  Pays('KM', '269', 'Comores', 'جزر القمر'),
  Pays('KN', '1', 'Saint-Christophe-et-Niévès', 'سانت كيتس ونيفيس'),
  Pays('KP', '850', 'Corée du Nord', 'كوريا الشمالية'),
  Pays('KR', '82', 'Corée du Sud', 'كوريا الجنوبية'),
  Pays('KW', '965', 'Koweït', 'الكويت'),
  Pays('KY', '1', 'Îles Caïmans', 'جزر كايمان'),
  Pays('KZ', '7', 'Kazakhstan', 'كازاخستان'),
  Pays('LA', '856', 'Laos', 'لاوس'),
  Pays('LB', '961', 'Liban', 'لبنان'),
  Pays('LC', '1', 'Sainte-Lucie', 'سانت لوسيا'),
  Pays('LI', '423', 'Liechtenstein', 'ليختنشتاين'),
  Pays('LK', '94', 'Sri Lanka', 'سريلانكا'),
  Pays('LR', '231', 'Liberia', 'ليبيريا'),
  Pays('LS', '266', 'Lesotho', 'ليسوتو'),
  Pays('LT', '370', 'Lituanie', 'ليتوانيا'),
  Pays('LU', '352', 'Luxembourg', 'لوكسمبورغ'),
  Pays('LV', '371', 'Lettonie', 'لاتفيا'),
  Pays('LY', '218', 'Libye', 'ليبيا'),
  Pays('MA', '212', 'Maroc', 'المغرب'),
  Pays('MC', '377', 'Monaco', 'موناكو'),
  Pays('MD', '373', 'Moldavie', 'مولدوفا'),
  Pays('ME', '382', 'Monténégro', 'الجبل الأسود'),
  Pays('MF', '590', 'Saint-Martin', 'سان مارتن'),
  Pays('MG', '261', 'Madagascar', 'مدغشقر'),
  Pays('MH', '692', 'Îles Marshall', 'جزر مارشال'),
  Pays('MK', '389', 'Macédoine du Nord', 'مقدونيا الشمالية'),
  Pays('ML', '223', 'Mali', 'مالي'),
  Pays('MM', '95', 'Birmanie (Myanmar)', 'ميانمار'),
  Pays('MN', '976', 'Mongolie', 'منغوليا'),
  Pays('MO', '853', 'Macao', 'مكاو'),
  Pays('MP', '1', 'Îles Mariannes du Nord', 'جزر ماريانا الشمالية'),
  Pays('MQ', '596', 'Martinique', 'جزر المارتينيك'),
  mauritanie,
  Pays('MS', '1', 'Montserrat', 'مونتسرات'),
  Pays('MT', '356', 'Malte', 'مالطا'),
  Pays('MU', '230', 'Maurice', 'موريشيوس'),
  Pays('MV', '960', 'Maldives', 'جزر المالديف'),
  Pays('MW', '265', 'Malawi', 'ملاوي'),
  Pays('MX', '52', 'Mexique', 'المكسيك'),
  Pays('MY', '60', 'Malaisie', 'ماليزيا'),
  Pays('MZ', '258', 'Mozambique', 'موزمبيق'),
  Pays('NA', '264', 'Namibie', 'ناميبيا'),
  Pays('NC', '687', 'Nouvelle-Calédonie', 'كاليدونيا الجديدة'),
  Pays('NE', '227', 'Niger', 'النيجر'),
  Pays('NF', '672', 'Île Norfolk', 'جزيرة نورفولك'),
  Pays('NG', '234', 'Nigeria', 'نيجيريا'),
  Pays('NI', '505', 'Nicaragua', 'نيكاراغوا'),
  Pays('NL', '31', 'Pays-Bas', 'هولندا'),
  Pays('NO', '47', 'Norvège', 'النرويج'),
  Pays('NP', '977', 'Népal', 'نيبال'),
  Pays('NR', '674', 'Nauru', 'ناورو'),
  Pays('NU', '683', 'Niue', 'نيوي'),
  Pays('NZ', '64', 'Nouvelle-Zélande', 'نيوزيلندا'),
  Pays('OM', '968', 'Oman', 'عُمان'),
  Pays('PA', '507', 'Panama', 'بنما'),
  Pays('PE', '51', 'Pérou', 'بيرو'),
  Pays('PF', '689', 'Polynésie française', 'بولينيزيا الفرنسية'),
  Pays('PG', '675', 'Papouasie-Nouvelle-Guinée', 'بابوا غينيا الجديدة'),
  Pays('PH', '63', 'Philippines', 'الفلبين'),
  Pays('PK', '92', 'Pakistan', 'باكستان'),
  Pays('PL', '48', 'Pologne', 'بولندا'),
  Pays('PM', '508', 'Saint-Pierre-et-Miquelon', 'سان بيير ومكويلون'),
  Pays('PR', '1', 'Porto Rico', 'بورتوريكو'),
  Pays('PS', '970', 'Palestine', 'فلسطين'),
  Pays('PT', '351', 'Portugal', 'البرتغال'),
  Pays('PW', '680', 'Palaos', 'بالاو'),
  Pays('PY', '595', 'Paraguay', 'باراغواي'),
  Pays('QA', '974', 'Qatar', 'قطر'),
  Pays('RE', '262', 'La Réunion', 'روينيون'),
  Pays('RO', '40', 'Roumanie', 'رومانيا'),
  Pays('RS', '381', 'Serbie', 'صربيا'),
  Pays('RU', '7', 'Russie', 'روسيا'),
  Pays('RW', '250', 'Rwanda', 'رواندا'),
  Pays('SA', '966', 'Arabie saoudite', 'المملكة العربية السعودية'),
  Pays('SB', '677', 'Îles Salomon', 'جزر سليمان'),
  Pays('SC', '248', 'Seychelles', 'سيشل'),
  Pays('SD', '249', 'Soudan', 'السودان'),
  Pays('SE', '46', 'Suède', 'السويد'),
  Pays('SG', '65', 'Singapour', 'سنغافورة'),
  Pays('SH', '290', 'Sainte-Hélène', 'سانت هيلينا'),
  Pays('SI', '386', 'Slovénie', 'سلوفينيا'),
  Pays('SJ', '47', 'Svalbard et Jan Mayen', 'سفالبارد وجان ماين'),
  Pays('SK', '421', 'Slovaquie', 'سلوفاكيا'),
  Pays('SL', '232', 'Sierra Leone', 'سيراليون'),
  Pays('SM', '378', 'Saint-Marin', 'سان مارينو'),
  Pays('SN', '221', 'Sénégal', 'السنغال'),
  Pays('SO', '252', 'Somalie', 'الصومال'),
  Pays('SR', '597', 'Suriname', 'سورينام'),
  Pays('SS', '211', 'Soudan du Sud', 'جنوب السودان'),
  Pays('ST', '239', 'Sao Tomé-et-Principe', 'ساو تومي وبرينسيبي'),
  Pays('SV', '503', 'Salvador', 'السلفادور'),
  Pays('SX', '1', 'Saint-Martin (partie néerlandaise)', 'سانت مارتن'),
  Pays('SY', '963', 'Syrie', 'سوريا'),
  Pays('SZ', '268', 'Eswatini', 'إسواتيني'),
  Pays('TC', '1', 'Îles Turques-et-Caïques', 'جزر توركس وكايكوس'),
  Pays('TD', '235', 'Tchad', 'تشاد'),
  Pays('TG', '228', 'Togo', 'توغو'),
  Pays('TH', '66', 'Thaïlande', 'تايلاند'),
  Pays('TJ', '992', 'Tadjikistan', 'طاجيكستان'),
  Pays('TK', '690', 'Tokelau', 'توكيلاو'),
  Pays('TL', '670', 'Timor oriental', 'تيمور - ليشتي'),
  Pays('TM', '993', 'Turkménistan', 'تركمانستان'),
  Pays('TN', '216', 'Tunisie', 'تونس'),
  Pays('TO', '676', 'Tonga', 'تونغا'),
  Pays('TR', '90', 'Turquie', 'تركيا'),
  Pays('TT', '1', 'Trinité-et-Tobago', 'ترينيداد وتوباغو'),
  Pays('TV', '688', 'Tuvalu', 'توفالو'),
  Pays('TW', '886', 'Taïwan', 'تايوان'),
  Pays('TZ', '255', 'Tanzanie', 'تنزانيا'),
  Pays('UA', '380', 'Ukraine', 'أوكرانيا'),
  Pays('UG', '256', 'Ouganda', 'أوغندا'),
  Pays('US', '1', 'États-Unis', 'الولايات المتحدة'),
  Pays('UY', '598', 'Uruguay', 'أورغواي'),
  Pays('UZ', '998', 'Ouzbékistan', 'أوزبكستان'),
  Pays('VA', '39', 'Vatican', 'الفاتيكان'),
  Pays('VC', '1', 'Saint-Vincent-et-les Grenadines', 'سانت فنسنت وجزر غرينادين'),
  Pays('VE', '58', 'Venezuela', 'فنزويلا'),
  Pays('VG', '1', 'Îles Vierges britanniques', 'جزر فيرجن البريطانية'),
  Pays('VI', '1', 'Îles Vierges des États-Unis', 'جزر فيرجن الأمريكية'),
  Pays('VN', '84', 'Viêt Nam', 'فيتنام'),
  Pays('VU', '678', 'Vanuatu', 'فانواتو'),
  Pays('WF', '681', 'Wallis-et-Futuna', 'جزر والس وفوتونا'),
  Pays('WS', '685', 'Samoa', 'ساموا'),
  Pays('XK', '383', 'Kosovo', 'كوسوفو'),
  Pays('YE', '967', 'Yémen', 'اليمن'),
  Pays('YT', '262', 'Mayotte', 'مايوت'),
  Pays('ZA', '27', 'Afrique du Sud', 'جنوب أفريقيا'),
  Pays('ZM', '260', 'Zambie', 'زامبيا'),
  Pays('ZW', '263', 'Zimbabwe', 'زيمبابوي'),
];
