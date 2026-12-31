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
let essai = false, numeroSite = null, aEnvoyer = null, manuel = false, whatsapp = false, verifie = false, code = null, reprise = 0;
let annuaire = [], apercu = [], demandes = [], reponses = [], chantiers = [], classement = [], paliers = [];
let profil = null, fiche = null, parrainage = null, admin = false, charge = false, nouveauMdp = false;
const trouve = id => annuaire.find(a => a.id === id);

const artisan = a => ({id: a.id, nom: a.nom, metier: a.metier, ville: a.ville, arr: a.secteur || '', quartier: a.quartier || '',
  exp: a.experience, prix: a.deplacement_dh, bio: a.presentation, exemple: a.exemple, trophee: a.trophee, score: a.score, n: a.chantiers_notes,
  notes: [a.qualite, a.ponctualite, a.prix_respecte, a.proprete].map(Number),
  verifs: [a.identite_verifiee && 'id', a.metier_verifie && 'metier', a.references_verifiees && 'ref'].filter(Boolean)});
const demande = d => ({...d, arr: d.secteur || '', quartier: d.quartier || ''});
const moyenne = a => a.notes.reduce((s, x) => s + x, 0) / 4;

async function chargePublic() {
  const r = (await API.lire('reglages?select=whatsapp,numero_whatsapp,essai').catch(() => []))[0]; essai = r?.essai === true; whatsapp = r?.whatsapp === true; numeroSite = r?.numero_whatsapp || null;
  verifie = !!API.user && await API.rpc('compte_verifie') === true;
  // Sans numéro vérifié, la base ne donne que des nombres : aucune fiche ne sort.
  const [a, c, p] = await Promise.all([verifie ? API.lire('artisans_publics?select=*') : API.rpc('apercu_annuaire'), API.lire('classement_parrains?select=*'), API.lire('paliers?select=*&order=rang.asc')]);
  annuaire = verifie ? a.map(artisan) : []; apercu = verifie ? [] : a; classement = c; paliers = p; charge = true;
}

async function chargeCompte() {
  profil = fiche = parrainage = aEnvoyer = null; admin = false; demandes = []; reponses = []; chantiers = [];
  const u = API.user; if (!u) return;
  profil = (await API.lire('profils?select=*&id=eq.' + u.id))[0] || null;
  if (!profil) {
    // Première connexion : le profil est créé avec ce qui a été saisi à l'inscription.
    const m = u.user_metadata || {};
    if (!m.nom) return;
    profil = await API.ajouter('profils', {id: u.id, nom: m.nom, ...(m.telephone && {telephone: m.telephone})});
    if (m.parrain) toast(await API.rpc('ajouter_parrain', {p_code: m.parrain}) ? 'Parrainage enregistré' : 'Code de parrainage inconnu');
  }
  const [f, d, r, p, ad] = await Promise.all([API.lire('artisans?select=*&user_id=eq.' + u.id),
    API.lire('demandes?select=*&client_id=eq.' + u.id + '&order=cree_le.desc'), API.lire('reponses?select=*&order=cree_le.asc'), API.rpc('mon_parrainage'), API.rpc('est_admin')]);
  fiche = f[0] || null; demandes = d.map(demande); reponses = r; parrainage = p[0]; admin = ad === true;
  aEnvoyer = await API.rpc('code_a_envoyer').catch(() => null);
  if (fiche) chantiers = (await API.rpc('demandes_pour_moi')).map(demande);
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

const cartesMetiers = (m = $('a-metier').value) => { $('cats').innerHTML = Object.entries(METIERS).map(([nom, d]) =>
    `<button type="button" data-cat="${nom}" aria-pressed="${nom === m}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="${d}"/></svg>${nom}</button>`).join(''); };
const combien = (n, v) => charge ? `${n} artisan${n > 1 ? 's' : ''}${v ? ' à ' + v : ''}` : 'Chargement des artisans';
function listeVisiteur(m, v) {
  const l = apercu.filter(x => (!m || x.metier === m) && (!v || x.ville === v)), n = l.reduce((s, x) => s + x.nombre, 0), ex = l.reduce((s, x) => s + x.exemples, 0);
  $('count').textContent = combien(n, v); $('proche').textContent = '';
  $('list').innerHTML = !charge ? '' : '<div style="grid-column:1/-1">' + vide(API.user ? 'Vérifiez votre numéro pour voir les artisans' : 'Inscrivez-vous pour voir les artisans',
    'Pour protéger les artisans, leurs fiches et leurs avis sont réservés aux personnes dont le compte est vérifié. ' + (API.user ? 'Votre compte ne l\'est pas encore.' : 'C\'est gratuit.') + (ex ? ` ${ex === n ? 'Pour le moment, ce sont des fiches' : ex + ' sont des fiches'} d'exemple.` : ''),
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
}

const ETAPES = {publiee: 'Publiée', acceptee: 'Artisan choisi', terminee: 'Terminée', notee: 'Notée'}, ORDRE = Object.keys(ETAPES);
const etapes = d => `<div class="steps">${ORDRE.map((e, i) => `<span class="${i <= ORDRE.indexOf(d.etape) ? 'on' : ''}">${ETAPES[e]}</span>`).join('')}</div>`;
const dh = n => Number(n).toLocaleString('fr-FR') + ' DH';
const prix = n => n ? dh(n) : 'Prix à voir sur place';
const quand = t => { const h = Math.floor((Date.now() - new Date(t)) / 36e5); return h < 1 ? 'à l\'instant' : h < 24 ? `il y a ${h} h` : h < 48 ? 'hier' : `il y a ${Math.floor(h / 24)} jours`; };
const corps = d => `<div><h3>${esc(d.metier)}, ${esc(lieu(d))}</h3><p class="note">${[quand(d.cree_le), d.delai, d.budget_dh && 'Budget : ' + dh(d.budget_dh)].filter(Boolean).map(esc).join('. ')}</p></div><p style="overflow-wrap:anywhere">${esc(d.description)}</p>`;
const tel = d => `<button class="btn alt" data-tel="${d.id}">Voir le téléphone</button>`;
const lesReponses = d => reponses.filter(r => r.demande_id === d.id && trouve(r.artisan_id));

function carteReponse(d, r) {
  const a = trouve(r.artisan_id);
  return `<div class="rep"><div><h3>${esc(a.nom)}</h3><p class="note">${esc(lieu(a))}${a.n ? `. ${fr(moyenne(a))}/5 sur ${a.n} chantier${a.n > 1 ? 's' : ''}` : '. Pas encore noté'}</p><span class="prix">${prix(r.prix_dh)}</span></div>${pastille(a)}
    <p style="overflow-wrap:anywhere">${esc(r.message)}</p><div class="row"><button class="btn" data-choix="${d.id}" data-art="${a.id}">Choisir</button><button class="btn alt" data-voir="${a.id}">Voir le profil</button></div></div>`;
}
function mesDemandes() {
  $('reqs').innerHTML = !profil ? vide('Connectez-vous pour suivre vos demandes', 'Vous retrouvez ici les réponses des artisans.', '<a class="btn" href="#compte">Se connecter ou s\'inscrire</a>')
    : demandes.map(d => {
      const a = trouve(d.artisan_id), nom = a ? esc(a.nom) : 'l\'artisan', l = lesReponses(d), r = reponses.find(x => x.demande_id === d.id && x.artisan_id === d.artisan_id);
      const suite = {publiee: () => (!verifie ? '<p><b>Les artisans ne la voient pas encore.</b> Vérifiez d\'abord votre numéro WhatsApp.</p><div class="row"><a class="btn" href="#compte">Vérifier mon numéro</a>'
          : l.length ? `<h3>${l.length} réponse${l.length > 1 ? 's' : ''}</h3>${l.map(x => carteReponse(d, x)).join('')}<div class="row">`
          : '<p class="note">Pas encore de réponse. Les artisans de votre ville voient votre demande.</p><div class="row">') + `<button class="btn alt" data-suppr="${d.id}">Supprimer la demande</button></div>`,
        acceptee: () => `<p>Artisan choisi : <b>${nom}</b>${r ? `, ${prix(r.prix_dh)}` : ''}</p><div class="row">${tel(d)}<button class="btn" data-fini="${d.id}">Les travaux sont terminés</button><button class="btn alt" data-annuler="${d.id}">Changer d'artisan</button></div>`,
        terminee: () => `<div class="row"><button class="btn" data-noter="${d.id}">Noter ${nom}</button></div>`, notee: () => `<p class="note">Vous avez noté ${nom}. Merci.</p>`}[d.etape]();
      return `<article class="req">${corps(d)}${etapes(d)}${suite}</article>`;
    }).join('') + '<div class="row"><a class="btn" href="#accueil">Publier une demande</a></div>';
  const n = verifie ? demandes.filter(d => d.etape === 'publiee').reduce((s, d) => s + lesReponses(d).length, 0) : 0;
  $('b-demandes').hidden = !n; $('b-demandes').textContent = n;
}

const ETATS = {ouverte: '', repondu: 'Réponse envoyée', perdue: 'Un autre artisan a été choisi', choisi: 'Vous êtes choisi'};
function mesChantiers() {
  const ok = fiche?.statut === 'valide', ouvertes = chantiers.filter(d => d.etat === 'ouverte'), ordre = {choisi: 0, ouverte: 1, repondu: 2, perdue: 3};
  $('b-chantiers').hidden = !ouvertes.length; $('b-chantiers').textContent = ouvertes.length;
  const ici = fiche && {...fiche, arr: fiche.secteur || '', quartier: fiche.quartier || ''};
  $('chantiers').innerHTML = !profil ? vide('Recevez les demandes de votre ville', 'Inscrivez-vous, créez votre fiche d\'artisan, puis répondez aux clients avec votre prix.', '<a class="btn" href="#compte">S\'inscrire ou se connecter</a>')
    : !fiche ? vide('Créez votre fiche d\'artisan', 'Dites votre métier et votre ville pour voir les demandes des clients.', `<a class="btn" href="#compte">${verifie ? 'Créer ma fiche' : 'Vérifier mon numéro d\'abord'}</a>`)
    : (ok ? `<p>Demandes pour : <b>${esc(fiche.metier)}, ${esc(fiche.ville)}</b></p>` : vide(STATUTS[fiche.statut][0], fiche.statut === 'refuse' && fiche.motif ? 'Motif : ' + esc(fiche.motif) : 'Vous verrez les demandes des clients dès que votre fiche sera vérifiée.'))
    + ([...chantiers].sort((a, b) => ordre[a.etat] - ordre[b.etat] || distance(a, ici) - distance(b, ici) || new Date(b.cree_le) - new Date(a.cree_le)).map(d => {
      const act = {ouverte: `<button class="btn" data-repondre="${d.id}">Répondre avec mon prix</button>`,
        repondu: `<button class="btn alt" data-repondre="${d.id}">Modifier ma réponse</button><button class="btn alt" data-retirer="${d.id}">Retirer</button>`, perdue: '',
        choisi: tel(d) + (d.etape === 'acceptee' ? `<button class="btn alt" data-annuler="${d.id}">Je ne peux plus le faire</button>` : '')}[d.etat];
      return `<article class="req">${ETATS[d.etat] ? `<div><span class="tag"${d.etat === 'choisi' ? ' style="background:var(--sun);color:#17193a"' : ''}>${ETATS[d.etat]}</span></div>` : ''}${corps(d)}
        <p class="note">${d.reponses ? `${d.reponses} réponse${d.reponses > 1 ? 's' : ''}` : 'Pas encore de réponse'} pour ${esc(d.client)}${d.mon_message ? ` Votre prix : ${prix(d.mon_prix)}` : ''}</p>${d.etat === 'choisi' && d.etape !== 'acceptee' ? '<p class="note">Travaux terminés.</p>' : ''}${act ? `<div class="row">${act}</div>` : ''}</article>`;
    }).join('') || (ok ? vide('Pas de demande pour le moment', 'Les nouvelles demandes de votre ville apparaissent ici. Revenez régulièrement.') : ''));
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

const STATUTS = {en_attente: ['Vérification en cours', 'Nous vous appellerons pour contrôler votre identité, votre métier et vos références.'], valide: ['Fiche en ligne', 'Répondez aux demandes de votre ville dans Chantiers.'], refuse: ['Fiche refusée', 'Contactez-nous pour en connaître la raison.']};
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
// Le site est fait pour le Maroc : « 06 12 34 56 78 » donne « +212612345678 », sans rien demander.
// Un numéro étranger reste possible s'il est tapé avec son indicatif : « +33 6 12 34 56 78 ».
function numero(saisie) {
  const s = saisie.replace(/[\s.\-()]/g, ''), inter = s.replace(/^00/, '+');
  const n = inter.startsWith('+') ? inter.slice(1).replace(/^2120/, '212') : '212' + s.replace(/^212(?=0?\d{9}$)/, '').replace(/^0/, '');
  if (!/^(212[5-8]\d{8}|(?!212)[1-9]\d{8,14})$/.test(n)) throw new Error('Ce numéro est incorrect. Exemple : 06 12 34 56 78');
  return '+' + n;
}
const identifiant = f => { const v = f.elements.qui.value.trim(); return v.includes('@') ? v : numero(v); }; // les premiers comptes, créés avec un numéro, marchent encore
// La page de connexion montre une seule chose à la fois : se connecter, s'inscrire, ou taper le code reçu.
let inscription = false;
// Le téléphone n'est pas demandé à l'inscription, mais à la première demande ou à la création de la fiche d'artisan.
function champsTel() {
  document.querySelectorAll('[data-tel]').forEach(l => { const non = !profil || !!profil.telephone; l.hidden = non; l.querySelector('input').disabled = non; });
}
async function garderTel(i) {
  if (!profil || profil.telephone) return;
  const telephone = numero($(i).value); await API.modifier('profils?id=eq.' + API.user.id, {telephone}); profil.telephone = telephone;
}
function modeInscription() {
  $('code').hidden = !code; $('login').hidden = !!code || inscription; $('signup').hidden = !!code || !inscription;
  $('bascule').hidden = !!code; $('bascule').textContent = inscription ? 'J\'ai déjà un compte' : 'Créer un compte'; $('c-tel').textContent = code?.email || code?.tel || '';
  $('c-titre').textContent = code?.tel ? 'Entrez le code reçu sur WhatsApp' : 'Entrez le code reçu par e-mail'; $('c-spam').hidden = !!code?.tel;
}

function compte() {
  modeInscription(); affiche(); champsTel();
  $('mdp').hidden = !nouveauMdp;
  if (!API.user) return;
  $('moi').innerHTML = `<h2>${esc(profil?.nom || 'Mon compte')}</h2><p>${[API.user.email, profil?.telephone].filter(Boolean).map(esc).join(', ')}${verifie && !admin ? ' (vérifié)' : ''}</p>${admin ? '<p><a class="btn" href="admin/">Ouvrir l\'administration</a></p>' : ''}<div class="row"><button class="btn alt" data-sortir>Se déconnecter</button></div>`;
  const reste = !verifie && profil && !profil.bloque, message = reste && numeroSite && aEnvoyer;
  $('join').hidden = !!fiche || !profil || !verifie; $('envoi').hidden = !message; $('verif').hidden = !reste || !profil.telephone || (!!message && !manuel);
  if (message) { $('e-tel').textContent = profil.telephone; $('e-lien').href = `https://wa.me/${numeroSite}?text=${encodeURIComponent('Mon code Anam3ak : ' + aEnvoyer)}`; }
  $('v-texte').textContent = `Anam3ak vous envoie un code sur WhatsApp au ${profil?.telephone}. Cela peut prendre quelques heures. Gardez cette page, ou revenez plus tard et connectez-vous pour taper le code.`;
  $('fiche').innerHTML = !fiche ? '' : `<div class="empty"><h3>${STATUTS[fiche.statut][0]}</h3><p>${esc(fiche.nom)}, ${esc(fiche.metier)}, ${esc(lieu({...fiche, arr: fiche.secteur}))}</p><p>${fiche.statut === 'refuse' && fiche.motif ? 'Motif : ' + esc(fiche.motif) : STATUTS[fiche.statut][1]}</p></div>`;
}
// Après l'envoi du message, le site demande toutes les 4 secondes si le numéro est validé, pendant 5 minutes.
let guet = 0;
function guetter() {
  clearInterval(guet); const fin = Date.now() + 300000;
  guet = setInterval(async () => {
    if (!API.user || verifie || Date.now() > fin) return clearInterval(guet);
    if (document.hidden || await API.rpc('compte_verifie').catch(() => false) !== true || verifie) return;
    clearInterval(guet); await recharge().catch(() => {}); if (verifie) valide();
  }, 4000);
}
const valide = () => { clearInterval(guet); manuel = false; if (location.hash === '#compte') location.hash = 'accueil'; toast('Numéro vérifié. Bienvenue'); };
const rendu = () => { liste(); cartesMetiers(); mesDemandes(); mesChantiers(); trophees(); compte(); };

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
${a.exemple ? '<p><b>Fiche inventée pour la démonstration.</b></p>' : ''}<p class="note">Pour travailler avec un artisan, publiez votre demande : il vous répond avec son prix.</p>`);
  const avis = (await API.lire('avis_publics?select=*&artisan_id=eq.' + id + '&commentaire=neq.&order=date.desc&limit=20').catch(() => []));
  if ($('avis-liste')) $('avis-liste').innerHTML = avis.map(v => `<div class="said"><b>${fr((v.qualite + v.ponctualite + v.prix_respecte + v.proprete) / 4)}/5</b><p>${esc(v.commentaire)}</p></div>`).join('');
}

function repondre(did) {
  const d = chantiers.find(x => x.id === did);
  ouvre(tete('<span></span>', d.mon_message ? 'Modifier ma réponse' : 'Répondre au client', `${esc(d.metier)}, ${esc(lieu(d))}`) + `<p style="overflow-wrap:anywhere">${esc(d.description)}</p>
    <form class="d" id="reponse" data-id="${did}"><label>Votre prix en DH<input id="r-prix" type="number" inputmode="numeric" min="1" max="10000000" value="${d.mon_prix || ''}"></label>
    <label class="check"><input type="checkbox" id="r-place" ${d.mon_message && !d.mon_prix ? 'checked' : ''}>Je dois voir sur place avant de donner un prix</label>
    <label>Votre message<textarea id="r-texte" rows="4" required minlength="3" maxlength="500" placeholder="Ce qui est compris, et quand vous pouvez venir">${esc(d.mon_message || '')}</textarea></label>
    <p class="note">Le client voit votre fiche, votre prix et votre message. Vos téléphones s'échangent s'il vous choisit.</p><button class="btn">Envoyer ma réponse</button></form>`);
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
const VUES = ['accueil', 'demandes', 'chantiers', 'artisans', 'trophees', 'compte', 'confiance'];
// Sans connexion, seule la page de connexion s'affiche, quelle que soit l'adresse demandée.
function affiche() {
  const h = location.hash.slice(1), v = !API.user ? 'connexion' : VUES.includes(h) ? h : 'accueil';
  ['connexion', ...VUES].forEach(x => $('v-' + x).hidden = x !== v);
  $('menu').hidden = !API.user;
  document.querySelectorAll('nav a').forEach(a => a.hash === '#' + v ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
}
function route() { affiche(); scrollTo(0, 0); }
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

// Une action qui engage demande deux touches sur le même bouton.
function deuxFois(b, texte, action) {
  if (b.dataset.sur) return action();
  const avant = b.textContent; b.dataset.sur = 1; b.textContent = texte;
  setTimeout(() => { if (b.isConnected) { delete b.dataset.sur; b.textContent = avant; } }, 6000);
}
// Après la connexion : la page de demande, ou Mon compte s'il reste un code ou un mot de passe à saisir.
async function bienvenue(message) {
  await recharge(); inscription = false;
  if (!verifie || nouveauMdp) location.hash = 'compte';
  else if (location.hash === '#compte') location.hash = 'accueil';
  route(); toast(message);
}

// ---------- Événements ----------
document.addEventListener('click', e => {
  if (e.target === dlg) return dlg.close();
  if (e.target.closest('[data-ferme-lien]')) return dlg.close();
  const b = e.target.closest('button'); if (!b) return;
  const d = b.dataset, suite = (nom, args, m) => fais(b, async () => { await API.rpc(nom, args); await recharge(); if (dlg.open) dlg.close(); if (m) toast(m); });
  if ('ferme' in d) dlg.close();
  else if (d.voir) voirProfil(d.voir);
  else if (d.cat) { $('a-metier').value = d.cat; cartesMetiers(); scrollTo({top: 0, behavior: 'smooth'}); $($('a-ville').value ? 'a-texte' : 'a-ville').focus({preventScroll: true}); }
  else if ('reset' in d) { $('f-metier').value = $('f-ville').value = ''; menuQuartier('f'); $('f-verif').checked = false; liste(); }
  else if (d.choix) deuxFois(b, 'Confirmer ce choix', () => suite('choisir_reponse', {p_demande: d.choix, p_artisan: d.art}, 'Artisan choisi. Vous pouvez l\'appeler'));
  else if (d.repondre) repondre(d.repondre);
  else if (d.retirer) deuxFois(b, 'Confirmer le retrait', () => suite('retirer_reponse', {p_demande: d.retirer}, 'Réponse retirée'));
  else if (d.annuler) deuxFois(b, 'Confirmer', () => suite('annuler_accord', {p_demande: d.annuler}, 'La demande est de nouveau ouverte aux artisans'));
  else if (d.fini) fais(b, async () => { await API.rpc('terminer_demande', {p_demande: d.fini}); await recharge(); noter(d.fini); });
  else if (d.noter) noter(d.noter);
  else if (d.tel) fais(b, async () => {
    const c = (await API.rpc('contact_demande', {p_demande: d.tel}))[0];
    b.outerHTML = c?.telephone ? `<a class="btn alt" href="tel:${esc(c.telephone)}">${esc(c.nom)} : ${esc(c.telephone)}</a><a class="btn alt" href="https://wa.me/${c.telephone.replace(/\D/g, '').replace(/^0/, '212')}" target="_blank" rel="noopener">WhatsApp</a>` : '<span class="note">Contact indisponible</span>';
  });
  else if (d.suppr) deuxFois(b, 'Confirmer la suppression', () => fais(b, async () => { await API.supprimer('demandes?id=eq.' + d.suppr); await recharge(); toast('Demande supprimée'); }));
  else if (d.crit) { notes[d.crit] = +d.n; b.parentNode.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', x === b)); }
  else if ('copie' in d) navigator.clipboard.writeText(lien()).then(() => toast('Lien copié'), () => toast(lien()));
  else if ('sortir' in d) fais(b, async () => { await API.deconnexion(); annuaire = []; history.replaceState(null, '', location.pathname); await recharge(); toast('Vous êtes déconnecté'); });
  else if ('recode' in d) fais(null, async () => { await (code.email ? API.renvoyerCodeEmail(code.email, code.oubli) : API.envoyerCode(code.tel, code.nouveau)); patiente(); toast('Nouveau code envoyé'); });
  else if ('annule' in d) attendre(null);
  else if ('manuel' in d) { manuel = true; compte(); $('verif').scrollIntoView({block: 'center'}); }
  else if ('inscription' in d) { inscription = !inscription; modeInscription(); scrollTo(0, 0); $(inscription ? 's-nom' : 'l-email').focus({preventScroll: true}); }
  else if ('oubli' in d) fais(b, async () => {
    const f = b.form;
    if (!f.elements.qui.reportValidity()) return;
    const qui = identifiant(f);
    if (!qui.includes('@') && !whatsapp) return toast('Écrivez à Anam3ak sur WhatsApp pour retrouver votre accès');
    if (!qui.includes('@')) { await API.envoyerCode(qui); return attendre({tel: qui, oubli: true}); }
    await API.oubli(qui); attendre({email: qui, oubli: true}); toast('Si ce compte existe, un code vient d\'être envoyé par e-mail');
  });
});

const lieuForm = p => { const z = zone(p); return {metier: $(p + '-metier').value, ville: $(p + '-ville').value, secteur: z.arr || null, quartier: z.quartier || null}; };
const ENVOIS = {
  find() { liste(); },
  async ask(f) {
    const d = {...lieuForm('a'), description: $('a-texte').value.trim(), delai: $('a-quand').value, budget_dh: +$('a-budget').value || null};
    if (d.description.length < 3) throw new Error('Décrivez votre besoin en quelques mots');
    await garderTel('a-tel');
    await API.ajouter('demandes', d);
    f.reset(); menuQuartier('a'); await recharge(); location.hash = 'demandes'; toast(verifie ? 'Votre demande est publiée' : 'Demande enregistrée. Vérifiez votre numéro pour que les artisans la voient');
  },
  async reponse(f) {
    const p = $('r-place').checked ? null : +$('r-prix').value || 0;
    if (p === 0) throw new Error('Donnez un prix, ou cochez la case « voir sur place »');
    await API.rpc('repondre', {p_demande: f.dataset.id, p_prix: p, p_message: $('r-texte').value.trim()});
    await recharge(); dlg.close(); toast('Réponse envoyée au client');
  },
  async avis(f) {
    if (notes.includes(0)) return toast('Donnez une note aux quatre points');
    const [q, po, pr, pp] = notes;
    await API.rpc('noter_artisan', {p_demande: f.dataset.id, p_qualite: q, p_ponctualite: po, p_prix: pr, p_proprete: pp, p_commentaire: $('av-texte').value.trim()});
    await recharge(); dlg.close(); toast('Merci, le score est mis à jour');
  },
  async login(f) {
    const qui = identifiant(f);
    try { await API.connexion(qui, f.elements.mdp.value); }
    catch (e) {
      if (e.code === 'email_not_confirmed') { attendre({email: qui}); return API.renvoyerCodeEmail(qui); }
      if (e.code !== 'phone_not_confirmed') throw e;
      await API.envoyerCode(qui, true); return attendre({tel: qui, nouveau: true});
    }
    f.reset(); await bienvenue('Bienvenue');
  },
  async signup(f) {
    const e = f.elements, parrain = e.parrain.value.trim();
    const email = e.email.value.trim(), mdp = e.mdp.value, data = {nom: e.nom.value.trim(), ...(parrain && {parrain})};
    if (essai) { await API.inscriptionEssai(email, mdp, data); await API.connexion(email, mdp); }
    else if (!await API.inscription(email, mdp, data)) { f.reset(); inscription = false; return attendre({email}); }
    f.reset(); await bienvenue('Compte créé. Bienvenue');
  },
  async verif(f) {
    const r = await API.rpc('verifier_numero', {p_code: $('v-code').value});
    f.reset(); if (r === 'faux') return toast('Ce code est faux. Relisez le message WhatsApp');
    if (r !== 'ok') return toast('Ce code n\'est plus valable, ou n\'a pas encore été envoyé');
    await recharge(); scrollTo(0, 0); toast('Numéro vérifié. Bienvenue');
  },
  async code() {
    const c = code; await (c.email ? API.verifierCodeEmail(c.email, $('c-code').value, c.oubli) : API.verifierCode(c.tel, $('c-code').value));
    nouveauMdp = !!c.oubli; attendre(null);
    await bienvenue(c.oubli ? 'Code accepté. Choisissez un nouveau mot de passe' : 'Compte vérifié. Bienvenue');
  },
  async mdp(f) { await API.motDePasse($('n-mdp').value); nouveauMdp = false; f.reset(); compte(); toast('Mot de passe changé'); },
  async join(f) {
    await garderTel('j-tel');
    await API.ajouter('artisans', {...lieuForm('j'), nom: $('j-nom').value.trim(), experience: +$('j-exp').value, deplacement_dh: +$('j-prix').value, presentation: $('j-bio').value.trim()});
    f.reset(); menuQuartier('j'); await recharge(); scrollTo(0, 0); toast('Fiche envoyée. Elle sera vérifiée');
  },
  async parrain() {
    if (!await API.rpc('ajouter_parrain', {p_code: $('p-code').value})) return toast('Ce code n\'est pas valable pour vous');
    await recharge(); toast('Parrainage enregistré');
  }
};
document.addEventListener('submit', e => {
  e.preventDefault(); const f = e.target, k = f.dataset.do || f.id;
  if (ENVOIS[k]) fais(e.submitter, async () => ENVOIS[k](f));
});
document.addEventListener('change', e => {
  if (e.target.id === 'p-visible') fais(null, async () => { await API.modifier('profils?id=eq.' + API.user.id, {classement_visible: e.target.checked}); await recharge(); });
});
['f', 'a', 'j'].forEach(p => $(p + '-ville').addEventListener('change', () => menuQuartier(p)));
['f-metier', 'f-ville', 'f-quartier', 'f-tri', 'f-verif'].forEach(i => $(i).addEventListener('change', liste));
$('a-metier').addEventListener('change', () => cartesMetiers());
// De retour sur la page, on recharge pour voir les nouvelles demandes et réponses.
document.addEventListener('visibilitychange', () => { if (!document.hidden && API.user && charge && !dlg.open) { const avant = verifie; recharge().then(() => { if (!avant && verifie) valide(); }).catch(() => {}); } });
$('e-lien').addEventListener('click', guetter);

// ---------- Démarrage ----------
const opts = (l, vide) => `<option value="">${vide}</option>` + l.map(x => `<option>${x}</option>`).join('');
['f', 'a', 'j'].forEach(p => {
  $(p + '-metier').innerHTML = opts(Object.keys(METIERS), p === 'f' ? 'Tous les métiers' : 'Choisir');
  $(p + '-ville').innerHTML = opts(VILLES, p === 'f' ? 'Tout le Maroc' : 'Choisir');
  menuQuartier(p);
});
const invitation = new URLSearchParams(location.search).get('parrain');
if (invitation) {
  $('s-parrain').value = invitation.slice(0, 7).toUpperCase(); inscription = true;
  history.replaceState(null, '', location.pathname + location.hash);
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
