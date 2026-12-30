{
const $ = id => document.getElementById(id);
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));

// ---------- Données de référence ----------
const METIERS = {
  'Plombier': 'M5 6h9a6 6 0 0 1 6 6v3h-6v-3H5zM17 19v2',
  'Électricien': 'M13 2L5 14h6l-1 8 8-12h-6z',
  'Peintre': 'M4 4h14v6H4zM18 7h3v6h-9v3M10 16h4v6h-4z',
  'Menuisier': 'M3 18L15 6l6 2-12 12zM6 15l2 2M9 12l2 2M12 9l2 2',
  'Maçon': 'M3 5h18v14H3zM3 12h18M9 5v7M15 12v7',
  'Carreleur': 'M4 4h7v7H4zM13 4h7v7h-7zM4 13h7v7H4zM13 13h7v7h-7z',
  'Climatisation': 'M12 2v20M3 7l18 10M21 7L3 17',
  'Serrurier': 'M8 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 12h10M18 12v4'
};
const VILLES = ['Agadir','Casablanca','Fès','Marrakech','Meknès','Oujda','Rabat','Tanger','Témara'];
const VERIFS = {id: ['Identité', 15], metier: ['Métier', 15], ref: ['Références', 10]};
const CRITERES = ['Qualité', 'Ponctualité', 'Prix respecté', 'Propreté'];

const ZONES = {e6: {arr: 'Zouagha', quartier: 'Bensouda'}, e7: {arr: 'Beni Makada', quartier: 'Bendibane'}, e11: {arr: 'Hamria', quartier: 'Hamria (Ville Nouvelle)'}, e13: {arr: 'Témara', quartier: 'Massira 1'}, e1: {arr: 'Hay Hassani', quartier: 'Oulfa'}, e2: {arr: 'Sidi Moumen', quartier: 'Hay Anassi'}, e3: {arr: 'Maârif', quartier: 'Derb Ghallef'}, e4: {arr: 'Yacoub El Mansour', quartier: 'Hay El Fath'}, e8: {arr: 'Aïn Chock', quartier: 'Sidi Maârouf'}, e10: {arr: 'Agdal-Ryad', quartier: 'Agdal'}};
// Profils d'exemple : [id, nom, métier, ville, expérience, déplacement, vérifs, nb notes, moyennes par critère]
const EXEMPLES = [
  ['e1','Youssef B.','Plombier','Casablanca',14,150,['id','metier','ref'],42,[4.8,4.6,4.7,4.5]],
  ['e2','Rachid M.','Plombier','Casablanca',6,100,['id'],9,[3.9,3.2,3.6,3.8]],
  ['e3','Hamza E.','Électricien','Casablanca',9,150,['id','metier','ref'],31,[4.7,4.8,4.5,4.6]],
  ['e4','Said O.','Électricien','Rabat',18,200,['id','metier'],27,[4.6,4.1,4.3,4.4]],
  ['e5','Khalid T.','Peintre','Marrakech',11,100,['id','metier','ref'],36,[4.5,4.7,4.8,4.9]],
  ['e6','Brahim A.','Menuisier','Fès',22,120,['id','metier','ref'],54,[4.9,4.2,4.6,4.5]],
  ['e7','Mustapha L.','Maçon','Tanger',15,200,['id','ref'],18,[4.3,3.8,4.0,3.9]],
  ['e8','Omar Z.','Carreleur','Casablanca',8,120,['id','metier'],22,[4.4,4.5,4.2,4.3]],
  ['e9','Anas K.','Climatisation','Agadir',5,180,['id','metier'],7,[4.6,4.9,4.4,4.8]],
  ['e10','Driss F.','Serrurier','Rabat',12,150,['id','metier','ref'],25,[4.7,4.6,4.1,4.8]],
  ['e11','Abdellah H.','Plombier','Meknès',10,100,['id','metier'],16,[4.4,4.0,4.5,4.2]],
  ['e12','Karim N.','Peintre','Oujda',3,80,[],4,[4.0,3.5,4.2,3.7]],
  ['e13','Nabil S.','Électricien','Témara',7,120,['id','metier'],13,[4.3,4.4,4.1,4.5]]
].map(([id,nom,metier,ville,exp,prix,verifs,n,notes]) => ({id,nom,metier,ville,exp,prix,verifs,n,notes,bio:'',exemple:true,...ZONES[id]}));

// ---------- État, gardé dans ce navigateur ----------
// À remplacer par des appels serveur quand le backend existera.
const KEY = 'anam3ak-v1';
let state = {artisans: [], demandes: [], avis: []};
try { state = {...state, ...JSON.parse(localStorage.getItem(KEY) || '{}')}; } catch {}
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch {} };
const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
const tous = () => [...EXEMPLES, ...state.artisans];
const trouve = id => tous().find(a => a.id === id);

// ---------- Score de confiance ----------
function bilan(a) {
  const avis = state.avis.filter(v => v.artisan === a.id);
  const n = a.n + avis.length;
  const notes = CRITERES.map((_, i) => n ? (a.notes[i] * a.n + avis.reduce((s, v) => s + v.notes[i], 0)) / n : 0);
  const moy = notes.reduce((s, x) => s + x, 0) / CRITERES.length;
  const verif = a.verifs.reduce((s, k) => s + VERIFS[k][1], 0);
  return {n, notes, moy, avis, score: Math.round(verif + 60 * moy / 5 * Math.min(1, n / 10))};
}

// ---------- Quartiers ----------
// La valeur du menu est « secteur|quartier » ; un quartier vide veut dire tout le secteur.
const zone = p => { const [arr = '', quartier = ''] = $(p + '-quartier').value.split('|'); return {arr, quartier}; };
const lieu = x => [x.quartier || x.arr, x.ville].filter(Boolean).join(', ');
// 0 : même quartier, 1 : même secteur, 2 : ailleurs dans la ville, 3 : autre ville
const distance = (a, z) => a.ville !== z.ville ? 3 : !z.arr ? 0 : a.arr !== z.arr ? 2 : !z.quartier || a.quartier === z.quartier ? 0 : 1;
function menuQuartier(p) {
  const s = $(p + '-quartier'), arr = QUARTIERS[$(p + '-ville').value];
  s.parentNode.hidden = !arr; s.required = !!arr && p !== 'f';
  s.innerHTML = !arr ? '<option value=""></option>' : `<option value="">${p === 'f' ? 'Tous les quartiers' : 'Choisir'}</option>` + Object.entries(arr).map(([a, l]) =>
    `<optgroup label="${a}"><option value="${a}|">${p === 'f' ? 'Tout ' + a : a + ', autre quartier'}</option>${l.map(q => `<option value="${a}|${q}">${q}</option>`).join('')}</optgroup>`).join('');
}

// ---------- Rendu ----------
const fr = x => x.toFixed(1).replace('.', ',');
const pastille = (a, b) => b.n || a.verifs.length
  ? `<div class="score${b.score < 60 ? ' low' : ''}" aria-label="Score ${b.score} sur 100">${b.score}<small>/100</small></div>`
  : '<div class="score low new">Nouveau</div>';
const verifs = a => `<ul class="ver">${Object.entries(VERIFS).map(([k, [nom]]) => a.verifs.includes(k)
  ? `<li class="ok">✓ ${nom}</li>` : `<li class="no">${nom} non vérifié${k === 'metier' ? '' : k === 'id' ? 'e' : 'es'}</li>`).join('')}</ul>`;

function liste() {
  const m = $('f-metier').value, v = $('f-ville').value, tri = $('f-tri').value, z = {ville: v, ...zone('f')};
  const pres = a => z.arr ? distance(a, z) : 0;
  const r = tous().filter(a => (!m || a.metier === m) && (!v || a.ville === v) && (!$('f-verif').checked || a.verifs.length === 3))
    .map(a => [a, bilan(a)])
    .sort(([a, x], [b, y]) => pres(a) - pres(b) || (tri === 'prix' ? a.prix - b.prix : tri === 'n' ? y.n - x.n : y.score - x.score));
  $('proche').textContent = z.arr ? `Les plus proches de ${z.quartier || z.arr} d'abord` : '';
  $('count').textContent = `${r.length} artisan${r.length > 1 ? 's' : ''}${v ? ' à ' + v : ''}`;
  $('list').innerHTML = r.map(([a, b]) => `<article class="card">
    <div><h3>${esc(a.nom)}</h3><p>${esc(a.metier)}, ${esc(lieu(a))}</p>
    ${z.arr ? `<p><b>${[z.quartier ? 'Dans votre quartier' : 'Dans votre secteur', 'Même secteur', 'Ailleurs à ' + v][pres(a)]}</b></p>` : ''}<p class="note">${b.n ? `${fr(b.moy)}/5 sur ${b.n} chantier${b.n > 1 ? 's' : ''}` : 'Pas encore noté'}. Déplacement ${a.prix} DH</p></div>
    ${pastille(a, b)}${verifs(a)}<button class="btn alt" data-voir="${a.id}">Voir le profil</button></article>`).join('')
    || '<div class="empty"><h3>Aucun artisan pour cette recherche</h3><p>Publiez votre demande ou élargissez les filtres.</p><button class="btn" data-reset>Effacer les filtres</button></div>';
  $('cats').innerHTML = Object.entries(METIERS).map(([nom, d]) =>
    `<button type="button" data-cat="${nom}" aria-pressed="${nom === m}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>${nom}</button>`).join('');
}

const ETAPES = ['Publiée', 'Artisan choisi', 'Travaux terminés', 'Notée'];
function demandes() {
  $('reqs').innerHTML = state.demandes.map(d => {
    const a = d.artisan && trouve(d.artisan);
    const act = d.etape === 0 ? `<button class="btn" data-match="${d.id}">Voir les artisans disponibles</button>`
      : d.etape === 1 ? `<button class="btn" data-fini="${d.id}">Les travaux sont terminés</button>`
      : d.etape === 2 ? `<button class="btn" data-noter="${d.id}">Noter ${esc(a?.nom)}</button>` : '';
    return `<article class="req"><h3>${esc(d.metier)}, ${esc(lieu(d))}</h3><p style="overflow-wrap:anywhere">${esc(d.texte)}</p>
      <p class="note">${esc(d.quand)}${a ? `. Artisan : ${esc(a.nom)}` : ''}</p>
      <div class="steps">${ETAPES.map((e, i) => `<span class="${i <= d.etape ? 'on' : ''}">${e}</span>`).join('')}</div>
      <div class="row">${act}<button class="btn alt" data-suppr="${d.id}">Supprimer</button></div></article>`;
  }).join('') || '<div class="empty"><h3>Aucune demande pour le moment</h3><p>Décrivez votre problème ci-dessous, puis choisissez l\'artisan qui vous convient.</p></div>';
}

const barre = (nom, val, pct) => `<div class="pt"><b>${nom}</b><b>${val}</b><div class="track"><i style="width:${pct}%"></i></div></div>`;
$('pts').innerHTML = [['Identité contrôlée (CIN)', 15], ['Métier vérifié : diplôme, carte ou test pratique', 15], ['Références d\'anciens clients appelées', 10], ['Notes des clients après chantier', 60]]
  .map(([n, p]) => barre(n, p, p / 60 * 100)).join('');

// ---------- Fenêtres ----------
const dlg = $('dlg');
const ouvre = html => { $('dbody').innerHTML = html; if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; };
const tete = (gauche, titre, sous) => `<div class="dh">${gauche}<div><h2 id="dt" style="font-size:24px">${titre}</h2><p class="note">${sous}</p></div><button class="x" data-ferme aria-label="Fermer">×</button></div>`;

function profil(id) {
  const a = trouve(id), b = bilan(a);
  ouvre(tete(pastille(a, b), esc(a.nom), `${esc(a.metier)}, ${esc(lieu(a))}. ${a.exp} ans d'expérience`)
    + (a.bio ? `<p style="overflow-wrap:anywhere">${esc(a.bio)}</p>` : '') + verifs(a)
    + (b.n ? `<div class="pts">${CRITERES.map((c, i) => barre(c, fr(b.notes[i]), b.notes[i] * 20)).join('')}</div>` : '<p>Pas encore de chantier noté.</p>')
    + b.avis.filter(v => v.texte).map(v => `<div class="said"><b>${fr(v.notes.reduce((s, x) => s + x) / 4)}/5</b><p>${esc(v.texte)}</p></div>`).join('')
    + `<p class="note">Déplacement ${a.prix} DH${a.exemple ? '. Profil d\'exemple inventé' : ''}</p>
    <form class="d" id="devis" data-id="${a.id}"><label>Décrivez votre besoin<textarea id="dv-texte" rows="3" required maxlength="500"></textarea></label><button class="btn">Choisir cet artisan</button></form>`);
}

function choisir(did) {
  const d = state.demandes.find(x => x.id === did);
  const r = tous().filter(a => a.metier === d.metier).map(a => [a, bilan(a)])
    .sort(([a, x], [b, y]) => distance(a, d) - distance(b, d) || y.score - x.score);
  ouvre(tete('<span></span>', `${esc(d.metier)} pour votre demande`, `${esc(lieu(d))} : les plus proches d'abord`)
    + r.map(([a, b]) => `<div class="card"><div><h3>${esc(a.nom)}</h3><p>${esc(lieu(a))}. Déplacement ${a.prix} DH</p></div>${pastille(a, b)}<button class="btn" data-prend="${a.id}" data-dem="${did}">Choisir</button></div>`).join(''));
}

let notes = [];
function noter(did) {
  const d = state.demandes.find(x => x.id === did);
  notes = [0, 0, 0, 0];
  ouvre(tete('<span></span>', `Noter ${esc(trouve(d.artisan)?.nom)}`, 'De 1, mauvais, à 5, excellent')
    + `<form class="d" id="avis" data-id="${did}">${CRITERES.map((c, i) => `<fieldset class="rate"><legend>${c}</legend><div>${[1,2,3,4,5].map(n =>
      `<button type="button" data-crit="${i}" data-n="${n}" aria-pressed="false" aria-label="${c} : ${n} sur 5">${n}</button>`).join('')}</div></fieldset>`).join('')}
    <label>Votre commentaire<textarea id="av-texte" rows="3" maxlength="500"></textarea></label><button class="btn">Publier la note</button></form>`);
}

let tt;
const toast = m => { $('toast').textContent = m; $('toast').hidden = false; clearTimeout(tt); tt = setTimeout(() => $('toast').hidden = true, 3500); };
const maj = () => { save(); liste(); demandes(); };

// ---------- Navigation ----------
const VUES = ['artisans', 'demandes', 'inscription', 'confiance'];
function route() {
  const v = VUES.includes(location.hash.slice(1)) ? location.hash.slice(1) : 'artisans';
  VUES.forEach(x => $('v-' + x).hidden = x !== v);
  document.querySelectorAll('nav a').forEach(a => a.hash === '#' + v ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
  scrollTo(0, 0);
}
addEventListener('hashchange', route);

// ---------- Événements ----------
document.addEventListener('click', e => {
  const b = e.target.closest('button'); if (e.target === dlg) return dlg.close(); if (!b) return;
  const d = b.dataset, dem = id => state.demandes.find(x => x.id === id);
  if ('ferme' in d) dlg.close();
  else if (d.voir) profil(d.voir);
  else if (d.cat) { $('f-metier').value = $('f-metier').value === d.cat ? '' : d.cat; liste(); $('cats').querySelector(`[data-cat="${d.cat}"]`).focus(); }
  else if ('reset' in d) { $('f-metier').value = $('f-ville').value = ''; menuQuartier('f'); $('f-verif').checked = false; liste(); }
  else if (d.match) choisir(d.match);
  else if (d.prend) { Object.assign(dem(d.dem), {artisan: d.prend, etape: 1}); maj(); dlg.close(); toast('Artisan choisi'); }
  else if (d.fini) { dem(d.fini).etape = 2; maj(); noter(d.fini); }
  else if (d.noter) noter(d.noter);
  else if (d.suppr) {
    if (b.dataset.sur) { state.demandes = state.demandes.filter(x => x.id !== d.suppr); maj(); toast('Demande supprimée'); }
    else { b.dataset.sur = 1; b.textContent = 'Confirmer la suppression'; }
  }
  else if (d.crit) { notes[d.crit] = +d.n; b.parentNode.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', x === b)); }
});
document.addEventListener('submit', e => {
  e.preventDefault(); const f = e.target;
  if (f.id === 'find') { liste(); $('res').scrollIntoView({block: 'start'}); }
  if (f.id === 'ask') {
    state.demandes.unshift({id: uid(), metier: $('a-metier').value, ville: $('a-ville').value, ...zone('a'), texte: $('a-texte').value.trim(), quand: $('a-quand').value, etape: 0});
    f.reset(); menuQuartier('a'); maj(); scrollTo(0, 0); choisir(state.demandes[0].id);
  }
  if (f.id === 'devis') {
    const a = trouve(f.dataset.id);
    state.demandes.unshift({id: uid(), metier: a.metier, ville: a.ville, arr: a.arr, quartier: a.quartier, texte: $('dv-texte').value.trim(), quand: 'Date à convenir', etape: 1, artisan: a.id});
    maj(); dlg.close(); location.hash = 'demandes'; toast('Demande enregistrée');
  }
  if (f.id === 'avis') {
    if (notes.includes(0)) return toast('Donnez une note aux quatre points');
    const d = state.demandes.find(x => x.id === f.dataset.id);
    state.avis.push({artisan: d.artisan, demande: d.id, notes: [...notes], texte: $('av-texte').value.trim()});
    d.etape = 3; maj(); dlg.close(); toast('Merci, le score est mis à jour');
  }
  if (f.id === 'join') {
    const a = {id: uid(), nom: $('j-nom').value.trim(), tel: $('j-tel').value.trim(), metier: $('j-metier').value, ville: $('j-ville').value, ...zone('j'),
      exp: +$('j-exp').value, prix: +$('j-prix').value, bio: $('j-bio').value.trim(), verifs: [], n: 0, notes: [0, 0, 0, 0]};
    state.artisans.push(a); f.reset(); menuQuartier('j'); maj(); location.hash = 'artisans'; profil(a.id); toast('Profil créé');
  }
});
['f', 'a', 'j'].forEach(p => $(p + '-ville').addEventListener('change', () => menuQuartier(p)));
['f-metier', 'f-ville', 'f-quartier', 'f-tri', 'f-verif'].forEach(i => $(i).addEventListener('change', liste));

// ---------- Démarrage ----------
const opts = (l, vide) => `<option value="">${vide}</option>` + l.map(x => `<option>${x}</option>`).join('');
['f', 'a', 'j'].forEach(p => {
  $(p + '-metier').innerHTML = opts(Object.keys(METIERS), p === 'f' ? 'Tous les métiers' : 'Choisir');
  $(p + '-ville').innerHTML = opts(VILLES, p === 'f' ? 'Tout le Maroc' : 'Choisir');
  menuQuartier(p);
});
liste(); demandes(); route();
}
