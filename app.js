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

// ---------- État, chargé depuis la base ----------
let whatsapp = false, verifie = false, code = null, reprise = 0;
let annuaire = [], apercu = [], demandes = [], recues = [], ouvertes = [], classement = [], paliers = [];
let profil = null, fiche = null, parrainage = null, admin = false, charge = false, nouveauMdp = false;
const trouve = id => annuaire.find(a => a.id === id);

const artisan = a => ({id: a.id, nom: a.nom, metier: a.metier, ville: a.ville, arr: a.secteur || '', quartier: a.quartier || '',
  exp: a.experience, prix: a.deplacement_dh, bio: a.presentation, exemple: a.exemple, trophee: a.trophee, score: a.score, n: a.chantiers_notes,
  notes: [a.qualite, a.ponctualite, a.prix_respecte, a.proprete].map(Number),
  verifs: [a.identite_verifiee && 'id', a.metier_verifie && 'metier', a.references_verifiees && 'ref'].filter(Boolean)});
const demande = d => ({...d, arr: d.secteur || '', quartier: d.quartier || ''});
const moyenne = a => a.notes.reduce((s, x) => s + x, 0) / 4;

async function chargePublic() {
  whatsapp = (await API.lire('reglages?select=whatsapp').catch(() => []))[0]?.whatsapp === true;
  verifie = !!API.user && await API.rpc('compte_verifie') === true;
  // Sans numéro vérifié, la base ne donne que des nombres : aucune fiche ne sort.
  const [a, c, p] = await Promise.all([verifie ? API.lire('artisans_publics?select=*') : API.rpc('apercu_annuaire'), API.lire('classement_parrains?select=*'), API.lire('paliers?select=*&order=rang.asc')]);
  annuaire = verifie ? a.map(artisan) : []; apercu = verifie ? [] : a; classement = c; paliers = p; charge = true;
}

async function chargeCompte() {
  profil = fiche = parrainage = null; admin = false; demandes = []; recues = []; ouvertes = [];
  const u = API.user; if (!u) return;
  profil = (await API.lire('profils?select=*&id=eq.' + u.id))[0] || null;
  if (!profil) {
    // Première connexion : le profil est créé avec ce qui a été saisi à l'inscription.
    const m = u.user_metadata || {};
    if (!m.nom || !m.telephone) return;
    profil = await API.ajouter('profils', {id: u.id, nom: m.nom, telephone: m.telephone});
    if (m.parrain) toast(await API.rpc('ajouter_parrain', {p_code: m.parrain}) ? 'Parrainage enregistré' : 'Code de parrainage inconnu');
  }
  const [f, d, p, ad] = await Promise.all([API.lire('artisans?select=*&user_id=eq.' + u.id),
    API.lire('demandes?select=*&client_id=eq.' + u.id + '&order=cree_le.desc'), API.rpc('mon_parrainage'), API.rpc('est_admin')]);
  fiche = f[0] || null; demandes = d.map(demande); parrainage = p[0]; admin = ad === true;
  if (fiche) recues = (await API.lire('demandes?select=*&artisan_id=eq.' + fiche.id + '&order=cree_le.desc')).map(demande);
  if (fiche?.statut === 'valide') ouvertes = (await API.lire(`demandes?select=*&etape=eq.publiee&client_id=neq.${u.id}&metier=eq.${encodeURIComponent(fiche.metier)}&ville=eq.${encodeURIComponent(fiche.ville)}&order=cree_le.desc`)).map(demande);
}
const recharge = async () => { await Promise.all([chargePublic(), chargeCompte()]); rendu(); };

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
const COULEURS = {Bronze: ['#c98149', '#8a4f24'], Argent: ['#c3ccdc', '#7d8aa3'], Or: ['#ffcb45', '#c08a00'], Diamant: ['#7fe0ff', '#1d86b8']};
const coupe = (t, taille = 22) => { const [c, f] = COULEURS[t] || ['#d5d8ee', '#9ba1c4'];
  return `<svg viewBox="0 0 48 48" width="${taille}" height="${taille}" aria-hidden="true"><path d="M12 10H5c0 9 4 14 10 14M36 10h7c0 9-4 14-10 14" fill="none" stroke="${f}" stroke-width="3.5"/><path d="M12 5h24v14c0 8-5 13-12 13S12 27 12 19z" fill="${c}"/><path d="M27 5h9v14c0 8-5 13-12 13 4-4 4-18 3-27z" fill="${f}" opacity=".45"/><path d="M21 31h6v6h-6z" fill="${f}"/><path d="M14 37h20v6H14z" rx="2" fill="${c}"/>${t === 'Diamant' ? '<path d="M18 13h12l3 4-9 9-9-9z" fill="#fff"/>' : '<path d="M24 10l2.3 4.8 5.2.7-3.8 3.6.9 5.2-4.6-2.5-4.6 2.5.9-5.2-3.8-3.6 5.2-.7z" fill="#fff" opacity=".9"/>'}</svg>`; };
const ruban = t => t ? `<span class="tag">${coupe(t, 18)}Parrain ${t}</span>` : '';
const exemple = a => a.exemple ? '<span class="tag ex">Exemple</span>' : '';
const pastille = a => a.n || a.verifs.length
  ? `<div class="score${a.score < 60 ? ' low' : ''}" aria-label="Score ${a.score} sur 100">${a.score}<small>/100</small></div>`
  : '<div class="score low new">Nouveau</div>';
const verifs = a => `<ul class="ver">${Object.entries(VERIFS).map(([k, [nom]]) => a.verifs.includes(k)
  ? `<li class="ok">✓ ${nom}</li>` : `<li class="no">${nom} non vérifié${k === 'metier' ? '' : k === 'id' ? 'e' : 'es'}</li>`).join('')}</ul>`;
const vide = (t, p, b = '') => `<div class="empty"><h3>${t}</h3><p>${p}</p>${b}</div>`;

const cartesMetiers = m => { $('cats').innerHTML = Object.entries(METIERS).map(([nom, d]) =>
    `<button type="button" data-cat="${nom}" aria-pressed="${nom === m}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>${nom}</button>`).join(''); };
const combien = (n, v) => charge ? `${n} artisan${n > 1 ? 's' : ''}${v ? ' à ' + v : ''}` : 'Chargement des artisans';
function listeVisiteur(m, v) {
  const l = apercu.filter(x => (!m || x.metier === m) && (!v || x.ville === v)), n = l.reduce((s, x) => s + x.nombre, 0), ex = l.reduce((s, x) => s + x.exemples, 0);
  $('count').textContent = combien(n, v); $('proche').textContent = ''; cartesMetiers(m);
  $('list').innerHTML = !charge ? '' : '<div style="grid-column:1/-1">' + vide(API.user ? 'Vérifiez votre numéro pour voir les artisans' : 'Inscrivez-vous pour voir les artisans',
    'Pour protéger les artisans, leurs fiches et leurs avis sont réservés aux personnes dont le numéro WhatsApp est vérifié. ' + (API.user ? 'Tapez le code que vous recevez sur WhatsApp.' : 'C\'est gratuit, et il ne faut pas d\'e-mail.') + (ex ? ` ${ex === n ? 'Pour le moment, ce sont des fiches' : ex + ' sont des fiches'} d'exemple.` : ''),
    `<a class="btn" href="#compte">${API.user ? 'Taper mon code' : 'Créer un compte ou se connecter'}</a>`) + '</div>';
}

function liste() {
  $('tri').hidden = !verifie;
  if (!verifie) return listeVisiteur($('f-metier').value, $('f-ville').value);
  const m = $('f-metier').value, v = $('f-ville').value, tri = $('f-tri').value, z = {ville: v, ...zone('f')};
  const pres = a => z.arr ? distance(a, z) : 0;
  const r = annuaire.filter(a => (!m || a.metier === m) && (!v || a.ville === v) && (!$('f-verif').checked || a.verifs.length === 3))
    .sort((a, b) => a.exemple - b.exemple || pres(a) - pres(b) || (tri === 'prix' ? a.prix - b.prix : tri === 'n' ? b.n - a.n : b.score - a.score));
  $('proche').textContent = z.arr ? `Les plus proches de ${z.quartier || z.arr} d'abord` : '';
  $('count').textContent = combien(r.length, v);
  $('list').innerHTML = r.map(a => `<article class="card">
    <div><h3>${esc(a.nom)}</h3><p>${esc(a.metier)}, ${esc(lieu(a))}</p>${exemple(a)}${ruban(a.trophee)}
    ${z.arr ? `<p><b>${[z.quartier ? 'Dans votre quartier' : 'Dans votre secteur', 'Même secteur', 'Ailleurs à ' + v][pres(a)]}</b></p>` : ''}<p class="note">${a.n ? `${fr(moyenne(a))}/5 sur ${a.n} chantier${a.n > 1 ? 's' : ''}` : 'Pas encore noté'}. Déplacement ${a.prix} DH</p></div>
    ${pastille(a)}${verifs(a)}<button class="btn alt" data-voir="${a.id}">Voir le profil</button></article>`).join('')
    || (charge ? vide('Aucun artisan pour cette recherche', 'Publiez votre demande ou élargissez les filtres.', '<button class="btn" data-reset>Effacer les filtres</button>') : '');
  cartesMetiers(m);
}

const ETAPES = {publiee: 'Publiée', artisan_choisi: 'Artisan choisi', acceptee: 'Acceptée', terminee: 'Terminée', notee: 'Notée'}, ORDRE = Object.keys(ETAPES);
const etapes = d => `<div class="steps">${ORDRE.map((e, i) => `<span class="${i <= ORDRE.indexOf(d.etape) ? 'on' : ''}">${ETAPES[e]}</span>`).join('')}</div>`;
const corps = d => `<h3>${esc(d.metier)}, ${esc(lieu(d))}</h3><p style="overflow-wrap:anywhere">${esc(d.description)}</p>`;
const tel = d => `<button class="btn alt" data-tel="${d.id}">Voir le téléphone</button>`;
function mesDemandes() {
  $('reqs').innerHTML = !profil ? vide('Connectez-vous pour suivre vos demandes', 'Votre compte garde vos demandes et vous met en relation avec l\'artisan choisi.', '<a class="btn" href="#compte">Se connecter ou s\'inscrire</a>')
    : demandes.map(d => {
      const a = trouve(d.artisan_id), nom = a ? esc(a.nom) : 'l\'artisan', ex = a?.exemple;
      const act = {publiee: `<button class="btn" data-match="${d.id}">Choisir un artisan</button><button class="btn alt" data-suppr="${d.id}">Supprimer</button>`,
        artisan_choisi: tel(d), acceptee: `<button class="btn" data-fini="${d.id}">Les travaux sont terminés</button>${ex ? '' : tel(d)}`,
        terminee: `<button class="btn" data-noter="${d.id}">Noter ${nom}</button>`, notee: ''}[d.etape];
      return `<article class="req">${corps(d)}<p class="note">${esc(d.delai)}${d.artisan_id ? `. Artisan : ${nom}${ex ? ' (exemple, personne ne viendra)' : ''}` : ''}${d.etape === 'artisan_choisi' ? '. En attente de sa réponse' : ''}</p>${etapes(d)}<div class="row">${act}</div></article>`;
    }).join('') || vide('Aucune demande pour le moment', 'Décrivez votre problème ci-dessous, puis choisissez l\'artisan qui vous convient.');
  $('recues').innerHTML = !fiche ? '' : '<h2>Demandes reçues</h2>' + (recues.map(d => `<article class="req">${corps(d)}<p class="note">${esc(d.delai)}</p>${etapes(d)}<div class="row">${
      d.etape === 'artisan_choisi' ? `<button class="btn" data-oui="${d.id}">Accepter</button><button class="btn alt" data-non="${d.id}">Refuser</button>` : ''}${tel(d)}</div></article>`).join('')
      || vide('Aucune demande reçue', fiche.statut === 'valide' ? 'Vous apparaissez dans l\'annuaire. Les clients peuvent vous choisir.' : 'Votre fiche doit d\'abord être vérifiée.'))
    + (ouvertes.length ? `<h3>Demandes ouvertes à ${esc(fiche.ville)}</h3><p class="note">Ces clients n'ont pas encore choisi leur artisan.</p>` + ouvertes.map(d => `<article class="req">${corps(d)}</article>`).join('') : '');
}

const barre = (nom, val, pct) => `<div class="pt"><b>${nom}</b><b>${val}</b><div class="track"><i style="width:${pct}%"></i></div></div>`;
$('pts').innerHTML = [['Identité contrôlée (CIN)', 15], ['Métier vérifié : diplôme, carte ou test pratique', 15], ['Références d\'anciens clients appelées', 10], ['Notes des clients après chantier', 60]]
  .map(([n, p]) => barre(n, p, p / 60 * 100)).join('');

const lien = () => location.origin + location.pathname + '?parrain=' + parrainage.code;
function trophees() {
  const p = parrainage;
  $('paliers').innerHTML = paliers.map(x => `<div class="${p && p.valides >= x.seuil ? 'got' : ''}">${coupe(x.trophee, 56)}<b>${x.trophee}</b><span>${x.seuil} filleul${x.seuil > 1 ? 's' : ''}</span></div>`).join('');
  $('monparrain').innerHTML = !p ? vide('Votre code vous attend', 'Créez un compte pour recevoir votre lien de parrainage.', '<a class="btn" href="#compte">Se connecter ou s\'inscrire</a>') : `
    <div class="mine">${coupe(p.trophee, 84)}<div><h3>${p.trophee ? 'Trophée ' + p.trophee : 'Pas encore de trophée'}</h3>
      <p>${p.valides} filleul${p.valides > 1 ? 's' : ''} validé${p.valides > 1 ? 's' : ''}, ${p.inscrits} inscrit${p.inscrits > 1 ? 's' : ''}</p></div></div>
    ${p.prochain ? barre('Prochain : ' + p.prochain, p.valides + ' / ' + p.seuil, p.valides / p.seuil * 100) : '<p><b>Vous avez le plus haut trophée.</b></p>'}
    <div class="code"><span>Votre code</span><b>${esc(p.code)}</b></div>
    <div class="row"><a class="btn" href="https://wa.me/?text=${encodeURIComponent('Je te conseille Anam3ak pour trouver un artisan vérifié au Maroc : ' + lien())}" target="_blank" rel="noopener">Partager sur WhatsApp</a><button class="btn alt" data-copie>Copier le lien</button></div>
    <label class="check"><input type="checkbox" id="p-visible" ${p.visible ? 'checked' : ''}>Afficher mon prénom et mon initiale dans le classement</label>
    ${p.peut_ajouter_parrain ? '<form class="row" id="parrain"><input id="p-code" aria-label="Code de votre parrain" placeholder="Code de votre parrain" required maxlength="7" style="flex:1 1 180px;width:auto"><button class="btn alt">Ajouter</button></form>' : ''}`;
  $('classement').innerHTML = classement.map((c, i) => `<li><b>${i + 1}</b>${coupe(c.trophee, 32)}<span>${esc(c.nom)} ${exemple(c)}</span><b>${c.valides}</b></li>`).join('') || '<li>Personne pour le moment. La première place est à prendre.</li>';
}

const STATUTS = {en_attente: ['Vérification en cours', 'Nous vous appellerons pour contrôler votre identité, votre métier et vos références.'], valide: ['Fiche en ligne', 'Vous apparaissez dans l\'annuaire.'], refuse: ['Fiche refusée', 'Contactez-nous pour en connaître la raison.']};
// ---------- Code WhatsApp ----------
// Le numéro en attente est gardé : passer dans WhatsApp peut faire recharger la page.
const ATTENTE = 'anam3ak-code';
try { code = JSON.parse(sessionStorage.getItem(ATTENTE)); } catch {}
function attendre(c) {
  code = c; try { c ? sessionStorage.setItem(ATTENTE, JSON.stringify(c)) : sessionStorage.removeItem(ATTENTE); } catch {}
  $('code').reset(); compte(); if (c) { patiente(); $('c-code').focus(); $('code').scrollIntoView({block: 'center'}); }
}
function patiente() {
  reprise = Date.now() + 60000; const b = $('c-re');
  const t = () => { const s = Math.ceil((reprise - Date.now()) / 1000); b.disabled = s > 0; b.textContent = s > 0 ? `Renvoyer un code dans ${s} s` : 'Renvoyer un code'; if (s > 0) setTimeout(t, 1000); };
  t();
}
// « 06 12 34 56 78 » et le pays choisi donnent « +212612345678 ».
function numero(indicatif, saisie) {
  const s = saisie.replace(/[\s.\-()]/g, ''), n = s.startsWith('+') ? s.slice(1) : s.startsWith('00') ? s.slice(2) : indicatif + s.replace(/^0/, '');
  if (!/^[1-9]\d{8,14}$/.test(n)) throw new Error('Ce numéro de téléphone est incorrect');
  return '+' + n;
}
const identifiant = () => { const v = $('l-email').value.trim(); return v.includes('@') ? v : numero($('l-pays').value, v); }; // l'e-mail ne sert qu'aux administrateurs
function modeInscription() {
  $('code').hidden = !code; $('login').hidden = $('signup').hidden = !$('code').hidden; $('c-tel').textContent = code?.tel || '';
}

function compte() {
  modeInscription();
  $('invite').hidden = !!API.user; $('mdp').hidden = !nouveauMdp; $('dedans').hidden = !API.user;
  if (!API.user) return;
  $('moi').innerHTML = `<h2>${esc(profil?.nom || 'Mon compte')}</h2><p>${[API.user.email, profil?.telephone].filter(Boolean).map(esc).join(', ')}${verifie && !admin ? ' (vérifié)' : ''}</p>${admin ? '<p><a class="btn" href="admin/">Ouvrir l\'administration</a></p>' : ''}<div class="row"><button class="btn alt" data-sortir>Se déconnecter</button></div>`;
  $('join').hidden = !!fiche || !profil || !verifie; $('verif').hidden = verifie || !profil || profil.bloque;
  $('v-texte').textContent = `Anam3ak vous envoie un code sur WhatsApp au ${profil?.telephone}. Cela peut prendre quelques heures. Gardez cette page, ou revenez plus tard et connectez-vous pour taper le code.`;
  $('fiche').innerHTML = !fiche ? '' : `<div class="empty"><h3>${STATUTS[fiche.statut][0]}</h3><p>${esc(fiche.nom)}, ${esc(fiche.metier)}, ${esc(lieu({...fiche, arr: fiche.secteur}))}</p><p>${fiche.statut === 'refuse' && fiche.motif ? 'Motif : ' + esc(fiche.motif) : STATUTS[fiche.statut][1]}</p></div>`;
}
const rendu = () => { liste(); mesDemandes(); trophees(); compte(); };

// ---------- Fenêtres ----------
const dlg = $('dlg');
const ouvre = html => { $('dbody').innerHTML = html; if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; };
const tete = (gauche, titre, sous) => `<div class="dh">${gauche}<div><h2 id="dt" style="font-size:24px">${titre}</h2><p class="note">${sous}</p></div><button class="x" data-ferme aria-label="Fermer">×</button></div>`;

async function voirProfil(id) {
  const a = trouve(id);
  ouvre(tete(pastille(a), esc(a.nom), `${esc(a.metier)}, ${esc(lieu(a))}. ${a.exp} ans d'expérience`)
    + `<div>${exemple(a)}${ruban(a.trophee)}</div>` + (a.bio ? `<p style="overflow-wrap:anywhere">${esc(a.bio)}</p>` : '') + verifs(a)
    + (a.n ? `<div class="pts">${CRITERES.map((c, i) => barre(c, fr(a.notes[i]), a.notes[i] * 20)).join('')}</div>` : '<p>Pas encore de chantier noté.</p>')
    + `<div id="avis-liste"></div><p class="note">Déplacement ${a.prix} DH. <a href="#confiance" data-ferme-lien>Comment le score est calculé</a></p>
    ${a.exemple ? '<p><b>Fiche inventée pour la démonstration.</b> Vous pouvez essayer le parcours, mais personne ne viendra.</p>' : ''}
    <form class="d" id="devis" data-id="${a.id}"><label>Décrivez votre besoin<textarea id="dv-texte" rows="3" required minlength="3" maxlength="500"></textarea></label><button class="btn">Choisir cet artisan</button></form>`);
  const avis = (await API.lire('avis_publics?select=*&artisan_id=eq.' + id + '&commentaire=neq.&order=date.desc&limit=20').catch(() => []));
  if ($('avis-liste')) $('avis-liste').innerHTML = avis.map(v => `<div class="said"><b>${fr((v.qualite + v.ponctualite + v.prix_respecte + v.proprete) / 4)}/5</b><p>${esc(v.commentaire)}</p></div>`).join('');
}

function choisir(did) {
  const d = demandes.find(x => x.id === did);
  const r = annuaire.filter(a => a.metier === d.metier && a.id !== fiche?.id).sort((a, b) => a.exemple - b.exemple || distance(a, d) - distance(b, d) || b.score - a.score);
  ouvre(tete('<span></span>', `${esc(d.metier)} pour votre demande`, `${esc(lieu(d))} : les plus proches d'abord`)
    + (r.map(a => `<div class="card"><div><h3>${esc(a.nom)}</h3><p>${esc(lieu(a))}. Déplacement ${a.prix} DH</p>${exemple(a)}${ruban(a.trophee)}</div>${pastille(a)}<button class="btn" data-prend="${a.id}" data-dem="${did}">Choisir</button></div>`).join('')
      || '<p>Aucun artisan de ce métier pour le moment. Votre demande reste visible par les prochains artisans validés de votre ville.</p>'));
}

let notes = [];
function noter(did) {
  const d = demandes.find(x => x.id === did);
  notes = [0, 0, 0, 0];
  ouvre(tete('<span></span>', `Noter ${esc(trouve(d.artisan_id)?.nom || 'l\'artisan')}`, 'De 1, mauvais, à 5, excellent')
    + `<form class="d" id="avis" data-id="${did}">${CRITERES.map((c, i) => `<fieldset class="rate"><legend>${c}</legend><div>${[1,2,3,4,5].map(n =>
      `<button type="button" data-crit="${i}" data-n="${n}" aria-pressed="false" aria-label="${c} : ${n} sur 5">${n}</button>`).join('')}</div></fieldset>`).join('')}
    <label>Votre commentaire<textarea id="av-texte" rows="3" maxlength="500"></textarea></label><p class="note">Votre note et votre commentaire seront publics, sans votre nom.</p><button class="btn">Publier la note</button></form>`);
}

let tt;
function toast(m) {
  (dlg.open ? dlg : document.body).append($('toast'));
  $('toast').textContent = m; $('toast').hidden = false; clearTimeout(tt); tt = setTimeout(() => $('toast').hidden = true, 4500);
}

// ---------- Navigation ----------
const VUES = ['artisans', 'demandes', 'trophees', 'compte', 'confiance'];
function route() {
  const v = VUES.includes(location.hash.slice(1)) ? location.hash.slice(1) : 'artisans';
  VUES.forEach(x => $('v-' + x).hidden = x !== v);
  document.querySelectorAll('nav a').forEach(a => a.hash === '#' + v ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
  scrollTo(0, 0);
}
addEventListener('hashchange', route);
// Déjà sur l'accueil, l'adresse ne change pas : le logo remonte quand même en haut de la page.
document.querySelector('.accueil').addEventListener('click', () => scrollTo(0, 0));

// Bloque le bouton pendant l'envoi et affiche l'erreur s'il y en a une.
async function fais(bouton, action) {
  if (bouton?.disabled) return;
  if (bouton) bouton.disabled = true;
  try { await action(); } catch (e) { toast(e.message); if (!API.user && profil) await recharge().catch(() => {}); }
  finally { if (bouton) bouton.disabled = false; }
}
function connecte() {
  if (profil && verifie) return true;
  if (dlg.open) dlg.close();
  location.hash = 'compte'; toast(profil ? 'Vérifiez d\'abord votre numéro WhatsApp' : 'Connectez-vous ou créez un compte pour continuer');
  return false;
}

// ---------- Événements ----------
document.addEventListener('click', e => {
  if (e.target === dlg) return dlg.close();
  if (e.target.closest('[data-ferme-lien]')) return dlg.close();
  const b = e.target.closest('button'); if (!b) return;
  const d = b.dataset, suite = (nom, args, m) => fais(b, async () => { await API.rpc(nom, args); await recharge(); if (dlg.open) dlg.close(); if (m) toast(m); });
  if ('ferme' in d) dlg.close();
  else if (d.voir) voirProfil(d.voir);
  else if (d.cat) { $('f-metier').value = $('f-metier').value === d.cat ? '' : d.cat; liste(); $('cats').querySelector(`[data-cat="${d.cat}"]`).focus(); }
  else if ('reset' in d) { $('f-metier').value = $('f-ville').value = ''; menuQuartier('f'); $('f-verif').checked = false; liste(); }
  else if (d.match) choisir(d.match);
  else if (d.prend) suite('choisir_artisan', {p_demande: d.dem, p_artisan: d.prend}, trouve(d.prend).exemple ? 'Artisan d\'exemple choisi' : 'Artisan choisi. Il doit maintenant accepter');
  else if (d.oui) suite('repondre_demande', {p_demande: d.oui, p_accepte: true}, 'Demande acceptée. Appelez le client');
  else if (d.non) suite('repondre_demande', {p_demande: d.non, p_accepte: false}, 'Demande refusée');
  else if (d.fini) fais(b, async () => { await API.rpc('terminer_demande', {p_demande: d.fini}); await recharge(); noter(d.fini); });
  else if (d.noter) noter(d.noter);
  else if (d.tel) fais(b, async () => {
    const c = (await API.rpc('contact_demande', {p_demande: d.tel}))[0];
    b.outerHTML = c ? `<a class="btn alt" href="tel:${esc(c.telephone)}">${esc(c.nom)} : ${esc(c.telephone)}</a>` : '<span class="note">Contact indisponible</span>';
  });
  else if (d.suppr) {
    if (b.dataset.sur) fais(b, async () => { await API.supprimer('demandes?id=eq.' + d.suppr); await recharge(); toast('Demande supprimée'); });
    else { b.dataset.sur = 1; b.textContent = 'Confirmer la suppression'; }
  }
  else if (d.crit) { notes[d.crit] = +d.n; b.parentNode.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', x === b)); }
  else if ('copie' in d) navigator.clipboard.writeText(lien()).then(() => toast('Lien copié'), () => toast(lien()));
  else if ('sortir' in d) fais(b, async () => { await API.deconnexion(); annuaire = []; await recharge(); toast('Vous êtes déconnecté'); });
  else if ('recode' in d) fais(null, async () => { await API.envoyerCode(code.tel, code.nouveau); patiente(); toast('Nouveau code envoyé sur WhatsApp'); });
  else if ('annule' in d) attendre(null);
  else if ('oubli' in d) fais(b, async () => {
    if (!$('l-email').reportValidity()) return;
    const qui = identifiant();
    if (!qui.includes('@') && !whatsapp) return toast('Écrivez à Anam3ak sur WhatsApp pour retrouver votre accès');
    if (!qui.includes('@')) { await API.envoyerCode(qui); return attendre({tel: qui, oubli: true}); }
    await API.oubli($('l-email').value.trim()); toast('Si ce compte existe, un lien vient d\'être envoyé par e-mail');
  });
});

const lieuForm = p => { const z = zone(p); return {metier: $(p + '-metier').value, ville: $(p + '-ville').value, secteur: z.arr || null, quartier: z.quartier || null}; };
const ENVOIS = {
  find() { liste(); $('res').scrollIntoView({block: 'start'}); },
  async ask(f) {
    if (!connecte()) return;
    const d = await API.ajouter('demandes', {...lieuForm('a'), description: $('a-texte').value.trim(), delai: $('a-quand').value});
    f.reset(); menuQuartier('a'); await recharge(); scrollTo(0, 0); choisir(d.id);
  },
  async devis(f) {
    if (!connecte()) return;
    const a = trouve(f.dataset.id);
    const d = await API.ajouter('demandes', {metier: a.metier, ville: a.ville, secteur: a.arr || null, quartier: a.quartier || null, description: $('dv-texte').value.trim()});
    try { await API.rpc('choisir_artisan', {p_demande: d.id, p_artisan: a.id}); }
    catch (e) { await API.supprimer('demandes?id=eq.' + d.id); throw e; }
    await recharge(); dlg.close(); location.hash = 'demandes'; toast(a.exemple ? 'Demande d\'essai enregistrée' : 'Demande envoyée. L\'artisan doit accepter');
  },
  async avis(f) {
    if (notes.includes(0)) return toast('Donnez une note aux quatre points');
    const [q, po, pr, pp] = notes;
    await API.rpc('noter_artisan', {p_demande: f.dataset.id, p_qualite: q, p_ponctualite: po, p_prix: pr, p_proprete: pp, p_commentaire: $('av-texte').value.trim()});
    await recharge(); dlg.close(); toast('Merci, le score est mis à jour');
  },
  async login(f) {
    const qui = identifiant();
    try { await API.connexion(qui, $('l-mdp').value); }
    catch (e) {
      if (e.code !== 'phone_not_confirmed') throw e;
      await API.envoyerCode(qui, true); return attendre({tel: qui, nouveau: true});
    }
    f.reset(); await recharge(); scrollTo(0, 0); toast('Bienvenue');
  },
  async signup(f) {
    const parrain = $('s-parrain').value.trim();
    const tel = numero($('s-pays').value, $('s-tel').value);
    const s = await API.inscriptionTel(tel, $('s-mdp').value, {nom: $('s-nom').value.trim(), telephone: tel, ...(parrain && {parrain})});
    f.reset(); if (!s) return attendre({tel, nouveau: true});
    await recharge(); scrollTo(0, 0); toast('Compte créé. Il reste à vérifier votre numéro');
  },
  async verif(f) {
    const r = await API.rpc('verifier_numero', {p_code: $('v-code').value});
    f.reset(); if (r === 'faux') return toast('Ce code est faux. Relisez le message WhatsApp');
    if (r !== 'ok') return toast('Ce code n\'est plus valable, ou n\'a pas encore été envoyé');
    await recharge(); scrollTo(0, 0); toast('Numéro vérifié. Bienvenue');
  },
  async code() {
    const c = code; await API.verifierCode(c.tel, $('c-code').value);
    nouveauMdp = !!c.oubli; attendre(null); await recharge(); scrollTo(0, 0);
    toast(c.oubli ? 'Numéro vérifié. Choisissez un nouveau mot de passe' : 'Numéro vérifié. Bienvenue');
  },
  async mdp(f) { await API.motDePasse($('n-mdp').value); nouveauMdp = false; f.reset(); compte(); toast('Mot de passe changé'); },
  async join(f) {
    await API.ajouter('artisans', {...lieuForm('j'), nom: $('j-nom').value.trim(), experience: +$('j-exp').value, deplacement_dh: +$('j-prix').value, presentation: $('j-bio').value.trim()});
    f.reset(); menuQuartier('j'); await recharge(); scrollTo(0, 0); toast('Fiche envoyée. Elle sera vérifiée');
  },
  async parrain() {
    if (!await API.rpc('ajouter_parrain', {p_code: $('p-code').value})) return toast('Ce code n\'est pas valable pour vous');
    await recharge(); toast('Parrainage enregistré');
  }
};
document.addEventListener('submit', e => {
  e.preventDefault(); const f = e.target;
  if (ENVOIS[f.id]) fais(e.submitter, async () => ENVOIS[f.id](f));
});
document.addEventListener('change', e => {
  if (e.target.id === 'p-visible') fais(null, async () => { await API.modifier('profils?id=eq.' + API.user.id, {classement_visible: e.target.checked}); await recharge(); });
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
const invitation = new URLSearchParams(location.search).get('parrain');
if (invitation) {
  $('s-parrain').value = invitation.slice(0, 7).toUpperCase();
  history.replaceState(null, '', location.pathname + (API.user ? location.hash : '#compte'));
}
(async () => {
  let type = null;
  try { type = await API.retourEmail(); } catch (e) { toast(e.message); }
  if (type) { nouveauMdp = type === 'recovery'; location.hash = 'compte'; }
  rendu(); route();
  const r = await Promise.allSettled([chargePublic(), chargeCompte()]);
  rendu();
  const ko = r.find(x => x.status === 'rejected');
  if (ko && !API.user) await recharge().catch(() => {}); // session expirée : on continue comme visiteur
  if (ko) { toast(ko.reason.message); if (!charge) { $('count').textContent = 'Annuaire indisponible'; } }
  else if (type === 'signup') toast('Adresse confirmée. Bienvenue');
})();
}
