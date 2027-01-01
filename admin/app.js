// Tableau de bord d'administration de Carnet. Ni dépendance, ni étape de build.
//
// La clé ci-dessous est publique (la même que dans l'appli) et n'ouvre rien seule.
// La protection est dans la base : admin_statistiques() refuse tout compte absent
// de private.admins ou connecté sans second facteur (migration 0013).
'use strict';

const BASE = 'https://ztrrgmtjrnoezaftleod.supabase.co';
const CLE = 'sb_publishable_hHgWojHmb3aFnXYw4bgtKg_cwA7YZ_Z';
const JETON = 'carnet-admin';

const $ = (id) => document.getElementById(id);
const nb = new Intl.NumberFormat('fr-FR');
const court = new Intl.NumberFormat('fr-FR', { notation: 'compact', maximumFractionDigits: 1 });
const mru = (n) => `${nb.format(n)} MRU`;

// ---------------------------------------------------------------- Connexion
// Le jeton reste dans cet onglet, sans renouvellement : au bout d'une heure au
// plus, ou onglet fermé, il faut se reconnecter.
let jeton = sessionStorage.getItem(JETON);
let facteur = null;

async function appel(chemin, { corps, methode = corps ? 'POST' : 'GET', avec = jeton } = {}) {
  let r;
  try {
    r = await fetch(BASE + chemin, {
      method: methode,
      headers: {
        apikey: CLE,
        ...(avec && { Authorization: `Bearer ${avec}` }),
        ...(corps && { 'Content-Type': 'application/json' }),
      },
      body: corps && JSON.stringify(corps),
    });
  } catch {
    throw Object.assign(new Error('Pas de connexion au serveur. Réessayez.'), { statut: 0 });
  }
  const texte = await r.text();
  let donnees = null;
  try { donnees = texte ? JSON.parse(texte) : null; } catch { /* réponse sans JSON */ }
  if (!r.ok) {
    throw Object.assign(new Error('Le serveur a refusé la demande. Réessayez.'),
      { statut: r.status, code: donnees?.error_code ?? donnees?.code });
  }
  return donnees;
}

function montrerPorte(etape, message = '') {
  $('tableau').hidden = true;
  $('bulle').hidden = true;
  $('porte').hidden = false;
  $('f-mdp').hidden = etape !== 'mdp';
  $('f-code').hidden = etape !== 'code';
  $('erreur').textContent = message;
  document.querySelector(etape === 'mdp' ? '[name=email]' : '[name=code]').focus();
}

function oublier() {
  clearInterval(minuterie);
  jeton = null;
  facteur = null;
  sessionStorage.removeItem(JETON);
  $('f-mdp').reset();
  $('f-code').reset();
  $('f-recherche').reset();
  pile = [];
  montrerVue('chiffres');
  $('inscription').hidden = true;
  $('qr').removeAttribute('src');
  $('lien-otp').removeAttribute('href');
  $('cle').textContent = '';
  for (const id of ['en-ligne', 'maintenant', 'periode', 'graphes', 'fiche']) $(id).replaceChildren();
}

function expliquer(e) {
  if (e.statut === 429) return 'Trop d\'essais. Attendez quelques minutes.';
  if (e.code === 'invalid_credentials') return 'E-mail ou mot de passe incorrect.';
  if (e.code === 'mfa_verification_failed') {
    return $('inscription').hidden ? 'Code incorrect ou expiré.'
      : 'Code incorrect. Dans l\'application de codes, supprimez les entrées Carnet, scannez ce QR code, puis tapez le nouveau code.';
  }
  return e.message;
}

function surEnvoi(id, action) {
  $(id).addEventListener('submit', async (ev) => {
    ev.preventDefault();
    const bouton = ev.target.querySelector('button');
    bouton.disabled = true;
    $('erreur').textContent = '';
    try {
      await action(new FormData(ev.target));
    } catch (e) {
      $('erreur').textContent = expliquer(e);
    } finally {
      bouton.disabled = false;
    }
  });
}

surEnvoi('f-mdp', async (f) => {
  const s = await appel('/auth/v1/token?grant_type=password',
    { corps: { email: f.get('email').trim(), password: f.get('mdp') }, avec: null });
  jeton = s.access_token;
  const facteurs = (s.user.factors ?? []).filter((x) => x.factor_type === 'totp');
  const pret = facteurs.find((x) => x.status === 'verified');
  if (pret) {
    facteur = pret.id;
  } else {
    // Une inscription commencée puis abandonnée empêcherait d'en refaire une.
    for (const x of facteurs) await appel(`/auth/v1/factors/${x.id}`, { methode: 'DELETE' });
    const n = await appel('/auth/v1/factors',
      { corps: { factor_type: 'totp', friendly_name: 'Administration', issuer: 'Carnet administration' } });
    facteur = n.id;
    const qr = n.totp.qr_code;
    $('qr').src = qr.startsWith('data:') ? qr : `data:image/svg+xml;utf-8,${encodeURIComponent(qr)}`;
    $('lien-otp').href = n.totp.uri;
    $('cle').textContent = n.totp.secret;
    $('inscription').hidden = false;
  }
  $('f-mdp').reset();
  montrerPorte('code');
});

surEnvoi('f-code', async (f) => {
  const d = await appel(`/auth/v1/factors/${facteur}/challenge`, { methode: 'POST' });
  const s = await appel(`/auth/v1/factors/${facteur}/verify`,
    { corps: { challenge_id: d.id, code: f.get('code') } });
  oublier();
  jeton = s.access_token;
  sessionStorage.setItem(JETON, jeton);
  dernierGeste = Date.now();
  suivreEnLigne();
  await charger();
});

$('retour').addEventListener('click', () => { oublier(); montrerPorte('mdp'); });
$('sortir').addEventListener('click', async () => {
  const ancien = jeton;
  oublier();
  montrerPorte('mdp');
  try { await appel('/auth/v1/logout?scope=local', { methode: 'POST', avec: ancien }); } catch { /* déjà fermé ici */ }
});

// Le site montre des noms et des dettes : sans un geste pendant 15 minutes, il se ferme.
let dernierGeste = Date.now();
for (const geste of ['pointerdown', 'keydown', 'scroll']) {
  addEventListener(geste, () => { if (jeton && !inactif()) dernierGeste = Date.now(); }, { passive: true, capture: true });
}
function inactif() { return Date.now() - dernierGeste > 15 * 60000; }
function fermerSiInactif() {
  if ($('tableau').hidden || !inactif()) return;
  $('sortir').click();
  $('erreur').textContent = 'Fermé après 15 minutes sans activité. Reconnectez-vous.';
}
setInterval(fermerSiInactif, 15000);
document.addEventListener('visibilitychange', fermerSiInactif);

// ---------------------------------------------------------------- Données
let periode = '30j';
let demande = 0;

// Boutiquiers et clients en ligne : relu chaque minute tant que l'onglet est visible.
let minuterie = null;

async function chargerEnLigne() {
  if (!jeton || document.hidden) return;
  const utilise = jeton;
  let d = null;
  try {
    d = await appel('/rest/v1/rpc/admin_en_ligne', { methode: 'POST' });
  } catch (e) {
    if (jeton === utilise && e.statut === 401) {
      oublier();
      montrerPorte('mdp', 'Session terminée. Reconnectez-vous.');
      return;
    }
  }
  if (jeton !== utilise) return;
  const valeur = (n) => (n == null ? '–' : nb.format(n));
  $('en-ligne').replaceChildren(
    tuile('Boutiquiers', valeur(d?.boutiquiers), 'patrons et assistants'),
    tuile('Clients', valeur(d?.clients), 'qui regardent leurs dettes'),
  );
}

function suivreEnLigne() {
  clearInterval(minuterie);
  minuterie = setInterval(chargerEnLigne, 60000);
  chargerEnLigne();
}
document.addEventListener('visibilitychange', chargerEnLigne);

async function charger() {
  const n = ++demande;
  for (const b of $('periodes').children) b.setAttribute('aria-pressed', b.dataset.p === periode);
  $('contenu').classList.add('attente');
  $('erreur-donnees').textContent = '';
  try {
    const d = await appel('/rest/v1/rpc/admin_statistiques', { corps: { p_periode: periode } });
    if (n !== demande || !jeton) return;
    $('porte').hidden = true;
    $('tableau').hidden = false;
    afficher(d);
  } catch (e) {
    if (n !== demande) return;
    if (e.statut === 401 || e.statut === 403) {
      oublier();
      montrerPorte('mdp', e.statut === 401 ? 'Session terminée. Reconnectez-vous.' : 'Ce compte n\'a pas accès à l\'administration.');
    } else if (e.statut === 404) {
      oublier();
      montrerPorte('mdp', 'Les statistiques ne sont pas encore activées dans la base (migration 0013).');
    } else {
      $('porte').hidden = true;
      $('tableau').hidden = false;
      $('erreur-donnees').textContent = e.message;
    }
  } finally {
    if (n === demande) $('contenu').classList.remove('attente');
  }
}

$('periodes').addEventListener('click', (ev) => {
  const p = ev.target.dataset.p;
  if (p) { periode = p; charger(); }
});

// ---------------------------------------------------------------- Affichage
function el(nom, classe, ...enfants) {
  const e = document.createElement(nom);
  if (classe) e.className = classe;
  e.append(...enfants.filter((x) => x != null));
  return e;
}

function tuile(nom, valeur, detail) {
  return el('div', 'tuile', el('div', 'nom', nom), el('div', 'valeur', valeur), el('div', 'detail', detail));
}

function pluriel(n, un, plusieurs) { return `${nb.format(n)} ${n > 1 ? plusieurs : un}`; }

function afficher(d) {
  const m = d.maintenant;
  $('maintenant').replaceChildren(
    tuile('Boutiques', nb.format(m.boutiques), `${nb.format(m.jamais_utilisees)} sans aucun crédit noté`),
    tuile('Actives sur 7 jours', nb.format(m.actives_7j), `${nb.format(m.actives_30j)} sur 30 jours`),
    tuile('Clients dans les carnets', nb.format(m.clients), pluriel(m.clients_debiteurs, 'doit de l\'argent', 'doivent de l\'argent')),
    tuile('Reste à payer', mru(m.encours_mru), 'toutes boutiques ensemble'),
    tuile('Clients inscrits', nb.format(m.comptes_clients), 'ont un compte pour voir leurs dettes'),
    tuile('Boutiques en équipe', nb.format(m.avec_equipe), '2 personnes ou plus'),
    tuile('Formules payantes', nb.format(m.formules_payantes), m.lancement_gratuit ? 'lancement gratuit en cours' : 'en cours de validité'),
    tuile('Comptes supprimés', nb.format(m.suppressions_en_attente), 'récupérables, moins de 30 jours'),
  );

  const p = d.periode;
  const a = d.precedente;
  const avant = (x) => `${x} sur la période précédente`;
  $('periode').replaceChildren(
    tuile('Nouvelles boutiques', nb.format(p.nouvelles_boutiques), avant(nb.format(a.nouvelles_boutiques))),
    tuile('Boutiques actives', nb.format(p.boutiques_actives), avant(nb.format(a.boutiques_actives))),
    tuile('Crédits notés', mru(p.credits_mru), `${pluriel(p.credits_nb, 'crédit', 'crédits')}, ${avant(mru(a.credits_mru))}`),
    tuile('Paiements notés', mru(p.paiements_mru), `${pluriel(p.paiements_nb, 'paiement', 'paiements')}, ${avant(mru(a.paiements_mru))}`),
  );

  const noms = { especes: 'Espèces', bankily: 'Bankily', masrvi: 'Masrvi', sedad: 'Sedad', non_precise: 'Non précisé' };
  $('graphes').replaceChildren(
    colonnes('Crédits et paiements (MRU)', d.serie, [['Crédits', 'credits_mru'], ['Paiements', 'paiements_mru']], mru),
    colonnes('Boutiques actives', d.serie, [['Boutiques actives', 'boutiques_actives']]),
    colonnes('Nouvelles boutiques', d.serie, [['Nouvelles boutiques', 'nouvelles_boutiques']]),
    colonnes('Nombre de crédits et de paiements', d.serie, [['Crédits', 'credits_nb'], ['Paiements', 'paiements_nb']]),
    liste('Moyens de paiement', 'Moyen', 'Paiements', d.moyens.map((x) => [noms[x.nom] ?? x.nom, x.nombre]), 'Aucun paiement sur la période.'),
    liste('Boutiques par quartier', 'Quartier', 'Boutiques', d.quartiers.map((x) => [x.nom ?? 'Autres ou non précisé', x.nombre]), 'Aucune boutique.'),
  );
  $('pied').textContent = `Calculé le ${new Date(d.calcule_le).toLocaleString('fr-FR', { dateStyle: 'long', timeStyle: 'short', timeZone: 'UTC' })}, heure de Nouakchott. `
    + 'Totaux seulement : ni nom, ni numéro, ni détail d\'une boutique. Un quartier apparaît à partir de 3 boutiques. '
    + 'Une boutique est active si elle a noté au moins une opération.';
}

function liste(titre, colNom, colNb, lignes, vide) {
  const carte = el('div', 'carte', el('h3', '', titre));
  carte.append(lignes.length ? tableau([colNom, colNb], lignes.map(([n, v]) => [n, nb.format(v)])) : el('p', 'vide', vide));
  return carte;
}

function tableau(entetes, lignes) {
  const tr = (cellules, type) => el('tr', '', ...cellules.map((c) => el(type, '', c)));
  return el('table', '', el('thead', '', tr(entetes, 'th')), el('tbody', '', ...lignes.map((l) => tr(l, 'td'))));
}

function jour(iso, format) {
  return new Date(`${iso}T00:00:00Z`).toLocaleDateString('fr-FR', { ...format, timeZone: 'UTC' });
}
const nomLong = (iso) => periode === '12m' ? jour(iso, { month: 'long', year: 'numeric' })
  : (periode === '13s' ? 'Semaine du ' : '') + jour(iso, { day: 'numeric', month: 'long' });
const nomCourt = (iso) => jour(iso, periode === '12m' ? { month: 'short' } : { day: 'numeric', month: 'short' });

function svg(nom, attributs, ...enfants) {
  const e = document.createElementNS('http://www.w3.org/2000/svg', nom);
  for (const [k, v] of Object.entries(attributs)) e.setAttribute(k, v);
  e.append(...enfants);
  return e;
}

// Une échelle ronde : 0, puis 2 à 5 pas entiers.
function echelle(max) {
  const brut = Math.max(max, 1) / 4;
  const dix = 10 ** Math.floor(Math.log10(brut));
  const pas = Math.max(1, [1, 2, 5, 10].map((x) => x * dix).find((x) => x >= brut));
  return { pas, haut: Math.max(pas, Math.ceil(max / pas) * pas) };
}

function colonnes(titre, serie, series, format = (n) => nb.format(n)) {
  const L = 520, H = 220, G = 44, B = 24, T = 8;
  const { pas, haut } = echelle(Math.max(...serie.flatMap((x) => series.map(([, c]) => x[c]))));
  const y = (v) => T + (H - T - B) * (1 - v / haut);
  const bande = (L - G) / serie.length;
  const large = Math.min(24, (bande * 0.75 - 2 * (series.length - 1)) / series.length);
  const dessin = svg('svg', { viewBox: `0 0 ${L} ${H}`, role: 'group', 'aria-label': titre });

  for (let v = 0; v <= haut; v += pas) {
    dessin.append(svg('line', { class: v ? 'g' : 'b', x1: G, x2: L, y1: y(v), y2: y(v) }),
      svg('text', { x: G - 6, y: y(v) + 4, 'text-anchor': 'end' }, haut >= 10000 ? court.format(v) : nb.format(v)));
  }
  const saut = Math.ceil(serie.length / 6);
  serie.forEach((x, i) => {
    const milieu = G + bande * (i + 0.5);
    const total = large * series.length + 2 * (series.length - 1);
    series.forEach(([, c], k) => {
      if (!x[c]) return;
      const gx = milieu - total / 2 + k * (large + 2), h = y(0) - y(x[c]), r = Math.min(4, h, large / 2);
      dessin.append(svg('path', { class: `s${k + 1}`,
        d: `M${gx},${y(0)}v${r - h}q0,${-r} ${r},${-r}h${large - 2 * r}q${r},0 ${r},${r}v${h - r}z` }));
    });
    // Depuis la fin, pour que la date la plus récente soit toujours écrite.
    if ((serie.length - 1 - i) % saut === 0) {
      dessin.append(svg('text', { x: Math.min(milieu, L - 16), y: H - 6, 'text-anchor': 'middle' }, nomCourt(x.debut)));
    }
    const zone = svg('rect', { class: 'zone', x: G + bande * i, y: T, width: bande, height: H - T - B, tabindex: 0, role: 'img',
      'aria-label': `${nomLong(x.debut)} : ${series.map(([n, c]) => `${n} ${format(x[c])}`).join(', ')}` });
    const montrer = () => bulle(zone, nomLong(x.debut), series.map(([n, c]) => [format(x[c]), n]));
    zone.addEventListener('pointerenter', montrer);
    zone.addEventListener('focus', montrer);
    zone.addEventListener('pointerleave', () => { $('bulle').hidden = true; });
    zone.addEventListener('blur', () => { $('bulle').hidden = true; });
    dessin.append(zone);
  });

  const carte = el('div', 'carte', el('h3', '', titre));
  if (series.length > 1) carte.append(el('div', 'legende', ...series.map(([n]) => el('span', '', n))));
  carte.append(dessin, el('details', '', el('summary', '', 'Voir les chiffres'),
    el('div', 'defile', tableau(['Date', ...series.map(([n]) => n)],
      serie.map((x) => [nomLong(x.debut), ...series.map(([, c]) => nb.format(x[c]))]).reverse()))));
  return carte;
}

function bulle(zone, quand, lignes) {
  const b = $('bulle');
  b.replaceChildren(el('div', 'quand', quand), ...lignes.map(([v, n]) => el('div', '', el('strong', '', v), lignes.length > 1 ? ` ${n}` : null)));
  b.hidden = false;
  const z = zone.getBoundingClientRect();
  b.style.left = `${Math.max(8, Math.min(z.left + z.width / 2 - b.offsetWidth / 2, innerWidth - b.offsetWidth - 8))}px`;
  b.style.top = `${Math.max(8, z.top - b.offsetHeight + 12)}px`;
}

// ---------------------------------------------------------------- Historique
// Pile des pages ouvertes : recherche, boutique, client. Rien dans l'adresse.
let pile = [];

function montrerVue(vue) {
  for (const b of $('vues').children) b.setAttribute('aria-pressed', b.dataset.v === vue);
  for (const v of ['chiffres', 'recherche']) $(v).hidden = v !== vue;
}
$('vues').addEventListener('click', (ev) => {
  const v = ev.target.dataset.v;
  if (!v) return;
  montrerVue(v);
  if (v === 'recherche') $('mot').focus();
});

async function consulter(fonction, corps) {
  const utilise = jeton;
  $('erreur-recherche').textContent = '';
  $('fiche').style.opacity = .5;
  try {
    const d = await appel(`/rest/v1/rpc/${fonction}`, { corps });
    return jeton === utilise ? d : null;
  } catch (e) {
    if (jeton !== utilise) return null;
    if (e.statut === 401) {
      oublier();
      montrerPorte('mdp', 'Session terminée. Reconnectez-vous.');
    } else {
      $('erreur-recherche').textContent = e.code === 'P0002' ? 'Cette fiche n\'existe plus.'
        : e.code === '22023' ? 'Tapez au moins 2 caractères.'
          : e.statut === 404 ? 'L\'historique n\'est pas encore activé dans la base (migration 0016).' : e.message;
    }
    return null;
  } finally {
    $('fiche').style.opacity = '';
  }
}

function ouvrirPage(contenu) {
  pile.push(contenu);
  montrerPage();
}
function montrerPage() {
  $('fiche').replaceChildren(...(pile.at(-1) ?? []));
  $('precedent').hidden = pile.length < 2;
  scrollTo(0, 0);
}
$('precedent').addEventListener('click', () => {
  $('erreur-recherche').textContent = '';
  pile.pop();
  montrerPage();
});

$('f-recherche').addEventListener('submit', async (ev) => {
  ev.preventDefault();
  const d = await consulter('admin_rechercher', { p_texte: $('mot').value });
  if (!d) return;
  pile = [];
  const limite = (l) => (l.length === 30 ? ' (30 premières réponses, précisez la recherche)' : '');
  ouvrirPage([
    carteTable(`Boutiques${limite(d.boutiques)}`, ['Boutique', 'Numéro', ['Clients']],
      d.boutiques.map((b) => [lien(b.nom, () => ouvrirBoutique(b.id), b.quartier), b.telephone || '–', [nb.format(b.clients)]]),
      'Aucune boutique trouvée.'),
    carteTable(`Clients${limite(d.clients)}`, ['Client', 'Numéro', 'Boutique', ['Reste dû']],
      d.clients.map((c) => [lien(c.nom, () => ouvrirClient(c.id), c.archive ? 'fiche archivée' : null), c.telephone || '–', c.boutique, [mru(c.solde_mru)]]),
      'Aucun client trouvé.'),
  ]);
});

async function ouvrirBoutique(id) {
  const d = await consulter('admin_boutique', { p_id: id });
  if (!d) return;
  const du = d.clients.reduce((s, c) => s + Math.max(0, c.solde_mru), 0);
  ouvrirPage([
    titre(d.nom, [d.quartier, `boutique créée le ${dateLongue(d.creee_le)}`]),
    el('div', 'tuiles',
      tuile('Reste à payer', mru(du), 'tous les clients ensemble'),
      tuile('Clients', nb.format(d.clients.filter((c) => !c.archive).length), pluriel(d.clients.filter((c) => c.solde_mru > 0).length, 'doit de l\'argent', 'doivent de l\'argent')),
      tuile('Opérations', nb.format(d.total), 'crédits, paiements, annulations')),
    carteTable('Équipe', ['Nom', 'Numéro', 'Rôle'],
      d.equipe.map((m) => [m.nom || '–', m.telephone || '–', (m.role === 'patron' ? 'Patron' : 'Assistant') + (m.actif ? '' : ' (retiré)')]), 'Personne.'),
    carteTable('Clients', ['Client', 'Numéro', 'Dernière opération', ['Reste dû']],
      d.clients.map((c) => [lien(c.nom, () => ouvrirClient(c.id), c.archive ? 'fiche archivée' : null), c.telephone || '–',
        c.derniere_le ? dateLongue(c.derniere_le) : '–', [mru(c.solde_mru)]]), 'Aucun client.'),
    historique(d, 'admin_boutique', id, true),
  ]);
}

async function ouvrirClient(id) {
  const d = await consulter('admin_client', { p_id: id });
  if (!d) return;
  ouvrirPage([
    titre(d.nom, [d.telephone || 'sans numéro', d.archive ? 'fiche archivée' : null]),
    el('p', 'vide', 'Boutique : ', lien(d.boutique, () => ouvrirBoutique(d.boutique_id))),
    el('div', 'tuiles',
      tuile('Reste dû', mru(d.solde_mru), 'dans cette boutique'),
      tuile('Opérations', nb.format(d.total), `fiche créée le ${dateLongue(d.cree_le)}`)),
    d.autres.length ? carteTable('Même numéro dans d\'autres boutiques', ['Boutique', 'Nom noté', ['Reste dû']],
      d.autres.map((a) => [lien(a.boutique, () => ouvrirClient(a.id)), a.nom, [mru(a.solde_mru)]])) : '',
    historique(d, 'admin_client', id, false),
  ]);
}

function historique(d, fonction, id, avecClient) {
  const carte = carteTable('Historique', ['Date', ...(avecClient ? ['Client'] : []), 'Opération', ['Montant'], ['Reste dû après']],
    d.operations.map((o) => ligneOperation(o, avecClient)), 'Aucune opération.');
  let vues = d.operations.length;
  if (vues < d.total) {
    const suite = el('button', '', 'Voir la suite');
    suite.addEventListener('click', async () => {
      suite.disabled = true;
      const s = await consulter(fonction, { p_id: id, p_decalage: vues });
      suite.disabled = false;
      if (!s) return;
      vues += s.operations.length;
      carte.querySelector('tbody').append(...s.operations.map((o) => rangee(ligneOperation(o, avecClient), 'td')));
      if (!s.operations.length || vues >= d.total) suite.remove();
    });
    carte.append(suite);
  }
  return carte;
}

const NOMS_MOYENS = { especes: 'Espèces', bankily: 'Bankily', masrvi: 'Masrvi', sedad: 'Sedad' };

function ligneOperation(o, avecClient) {
  const nom = { credit: 'Crédit', paiement: 'Paiement', annulation: o.type_annule === 'paiement' ? 'Annulation d\'un paiement' : 'Annulation d\'un crédit' }[o.type];
  const details = [o.description, NOMS_MOYENS[o.moyen], o.par && `noté par ${o.par}`].filter(Boolean).join(', ');
  const moins = o.type === 'paiement' || (o.type === 'annulation' && o.type_annule === 'credit');
  const montant = `${moins ? '−' : '+'} ${mru(o.montant_mru)}`;
  const date = new Date(o.saisi_le).toLocaleString('fr-FR', { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit', timeZone: 'UTC' });
  return [date, ...(avecClient ? [o.client] : []),
    el('span', '', nom + (o.annulee ? ' (annulé)' : ''), details ? sousTexte(details) : null),
    [o.annulee ? el('span', 'barre', montant) : montant], [mru(o.reste_mru)]];
}

function dateLongue(iso) {
  return new Date(iso).toLocaleDateString('fr-FR', { dateStyle: 'long', timeZone: 'UTC' });
}
function sousTexte(texte) {
  const s = el('span', 'sous', texte);
  s.dir = 'auto';
  return s;
}
function titre(nom, details) {
  const h = el('h2', '', nom);
  h.dir = 'auto';
  return el('div', '', h, el('p', 'vide', details.filter(Boolean).join(', ')));
}
function lien(nom, ouvrir, details) {
  const b = el('button', 'ouvrir', nom);
  b.dir = 'auto';
  b.type = 'button';
  b.addEventListener('click', ouvrir);
  return el('span', '', b, details ? sousTexte(details) : null);
}
// Une cellule entre crochets est un nombre, aligné à droite.
function rangee(cellules, type) {
  return el('tr', '', ...cellules.map((c) => {
    const td = el(type, Array.isArray(c) ? 'n' : '', ...[c].flat());
    if (typeof c === 'string') td.dir = 'auto';
    return td;
  }));
}
function carteTable(nom, entetes, lignes, vide) {
  return el('div', 'carte', el('h3', '', nom), lignes.length
    ? el('table', '', el('thead', '', rangee(entetes, 'th')), el('tbody', '', ...lignes.map((l) => rangee(l, 'td'))))
    : el('p', 'vide', vide));
}

if (jeton) { suivreEnLigne(); charger(); } else montrerPorte('mdp');
