// Administration d'Anam3ak. Cette page n'a aucun droit particulier : c'est la base qui vérifie,
// à chaque action, que la personne connectée est administrateur.
'use strict';
{
const $ = id => document.getElementById(id);
const METIERS = ['Plombier', 'Électricien', 'Peintre', 'Menuisier', 'Maçon', 'Carreleur', 'Climatisation', 'Serrurier'];
const VILLES = ['Agadir', 'Casablanca', 'Fès', 'Marrakech', 'Meknès', 'Oujda', 'Rabat', 'Tanger', 'Témara'];
const STATUTS = {en_attente: ['À vérifier', 'att'], valide: ['En ligne', 'ok'], refuse: ['Hors ligne', 'ko']};
const ETAPES = {publiee: 'Ouverte', acceptee: 'Artisan choisi', terminee: 'À noter', notee: 'Notée'};
let essai = false, numeroSite = '', whatsapp = false, R = {}, artisans = [], demandes = [], avis = [], comptes = [], equipe = {admins: [], journal: []}, paliers = [];
let onglet = 'accueil', exemples = false;
const F = {artisans: {q: '', statut: '', ville: '', metier: ''}, demandes: {q: '', etape: ''}, avis: {q: '', vu: ''}, comptes: {q: '', type: ''}};

// Construit les éléments sans HTML : les textes saisis par les visiteurs ne peuvent pas devenir du code.
function el(t, p = {}, ...e) {
  const n = document.createElement(t);
  for (const [k, v] of Object.entries(p)) k in n ? n[k] = v : n.setAttribute(k, v);
  n.append(...e.flat().filter(x => x != null && x !== false && x !== ''));
  return n;
}
const btn = (texte, action, classe = '') => { const b = el('button', {type: 'button', className: 'btn ' + classe, textContent: texte}); b.onclick = () => fais(b, action); return b; };
const p = (texte, className = '') => el('p', {className, textContent: texte});
const tag = (texte, classe = '') => el('span', {className: 'tag ' + classe, textContent: texte});
const champ = (texte, n, aide) => el('label', {}, texte, n, aide && el('span', {className: 'note', textContent: aide}));
const coche = (texte, v) => { const i = el('input', {type: 'checkbox', checked: !!v}); return {i, l: el('label', {className: 'check'}, i, texte)}; };
const liste = (l, v, vide) => { const s = el('select', {}, vide != null && new Option(vide, ''), l.map(x => Array.isArray(x) ? new Option(x[1], x[0]) : new Option(x, x))); s.value = v ?? ''; return s; };
const date = d => new Date(d).toLocaleDateString('fr-FR', {day: 'numeric', month: 'short', year: 'numeric'});
const jours = d => Math.floor((Date.now() - new Date(d)) / 864e5);
const age = d => { const j = jours(d); return j < 1 ? 'aujourd\'hui' : j === 1 ? 'hier' : `il y a ${j} jours`; };
const lieu = x => [x.quartier || x.secteur, x.ville].filter(Boolean).join(', ');
const simple = s => String(s ?? '').normalize('NFD').replace(/\p{M}/gu, '').toLowerCase();
const contient = (q, ...t) => { const m = simple(q).split(/\s+/).filter(Boolean), s = simple(t.join(' ')); return m.every(x => s.includes(x)); };
const inter = t => t.replace(/\D/g, '').replace(/^00/, '').replace(/^0/, '212');
const contact = (nom, t) => !t ? el('span', {textContent: nom + ' : pas encore de téléphone'}) : el('span', {}, nom + ' : ', el('a', {href: 'tel:' + t, textContent: t}), ', ', el('a', {href: 'https://wa.me/' + inter(t), target: '_blank', rel: 'noopener', textContent: 'WhatsApp'}));

let tt;
function toast(m) { const t = $('toast'); (dlg.open ? dlg : document.body).append(t); t.textContent = m; clearTimeout(tt); tt = setTimeout(() => t.textContent = '', 5000); }
async function fais(b, action) {
  if (b?.disabled) return;
  if (b) b.disabled = true;
  try { await action(); } catch (e) { if (!API.user) sortie('Votre session a expiré. Reconnectez-vous.'); else { const m = dlg.open && dlg.querySelector('.msg'); m ? m.textContent = e.message : toast(e.message); } }
  finally { if (b) b.disabled = false; }
}
const dlg = $('dlg');
function fenetre(titre, ...e) { dlg.replaceChildren(el('div', {className: 'pile'}, el('h2', {id: 'dt', textContent: titre}), ...e)); if (!dlg.open) dlg.showModal(); dlg.scrollTop = 0; }
const fermer = () => btn('Fermer', () => dlg.close(), 'alt');
// Demande une confirmation, et si besoin un mot à recopier pour ce qui ne peut pas être annulé.
function confirmer(titre, texte, oui, action, mot) {
  const i = mot && el('input', {autocomplete: 'off'});
  fenetre(titre, p(texte), mot && champ(`Écrivez ${mot} pour confirmer`, i), p('', 'msg'), el('div', {className: 'act'},
    btn(oui, async () => { if (mot && i.value.trim().toUpperCase() !== mot) throw new Error(`Écrivez ${mot} dans la case.`); await action(); }, 'non'), fermer()));
}
const agir = async (nom, args, message) => { await API.rpc(nom, args); if (dlg.open) dlg.close(); await charger(); toast(message); };

// ---------- Chargement ----------
async function charger() {
  const r = (await API.lire('reglages?select=whatsapp,numero_whatsapp,essai'))[0]; essai = r?.essai === true; whatsapp = r?.whatsapp === true; numeroSite = r?.numero_whatsapp || '';
  [R, artisans, demandes, avis, comptes, equipe, paliers] = await Promise.all([API.rpc('admin_resume'), API.rpc('admin_artisans'),
    API.rpc('admin_demandes', {p_exemples: exemples}), API.rpc('admin_avis', {p_exemples: exemples}), API.rpc('admin_comptes', {p_exemples: exemples}),
    API.rpc('admin_equipe'), API.lire('paliers?select=*&order=rang.asc')]);
  dessiner();
}

// ---------- Vues ----------
const VUES = {accueil: ['Tableau de bord', vAccueil], artisans: ['Artisans', vArtisans, () => R.a_verifier], demandes: ['Demandes', vDemandes, () => R.sans_reponse],
  avis: ['Avis', vAvis], comptes: ['Comptes', vComptes, () => attente().length], reglages: ['Réglages', vReglages], journal: ['Journal', vJournal]};
function aller(o, filtre) { if (filtre) Object.assign(F[o], filtre); onglet = o; dessiner(); scrollTo(0, 0); $('vue').focus({preventScroll: true}); }
function dessiner() {
  $('onglets').replaceChildren(...Object.entries(VUES).map(([k, [nom, , n]]) => {
    const b = el('button', {type: 'button', onclick: () => aller(k)}, nom, n?.() > 0 && el('i', {textContent: n()}));
    if (k === onglet) b.setAttribute('aria-current', 'page'); return b;
  }));
  $('vue').replaceChildren(...VUES[onglet][1]().filter(Boolean));
}
// Liste avec recherche : seule la liste est redessinée pendant la frappe.
function filtrable(nom, filtres, garde, carte, vide) {
  const f = F[nom], n = p('', 'note'), z = el('div', {className: 'liste'}), q = el('input', {type: 'search', placeholder: 'Chercher', value: f.q}); q.setAttribute('aria-label', 'Chercher');
  const maj = () => { const l = garde(f); n.textContent = `${l.length} résultat${l.length > 1 ? 's' : ''}`; n.setAttribute('role', 'status'); z.replaceChildren(...(l.length ? l.slice(0, 200).map(carte) : [p(vide, 'vide')]), ...(l.length > 200 ? [p('Seuls les 200 premiers sont affichés. Précisez votre recherche.', 'note')] : [])); };
  q.oninput = () => { f.q = q.value; maj(); };
  const s = filtres.map(([cle, l, tous]) => { const x = liste(l, f[cle], tous); x.setAttribute('aria-label', tous); x.onchange = () => { f[cle] = x.value; maj(); }; return x; });
  maj(); return [el('div', {className: 'filtres'}, q, s), interrupteur(), n, z];
}
function interrupteur() {
  if (!R.exemples) return null;
  const c = coche('Montrer aussi les données d\'exemple', exemples);
  c.i.onchange = () => { exemples = c.i.checked; fais(c.i, charger); }; return c.l;
}

function vAccueil() {
  const c = (n, t, o, f, feu) => o ? el('button', {type: 'button', className: feu && n ? 'feu' : '', onclick: () => aller(o, f)}, el('b', {textContent: n}), t) : el('div', {}, el('b', {textContent: n}), t);
  const vieilles = demandes.filter(d => !d.exemple && d.etape === 'publiee' && !d.reponses && jours(d.cree_le) >= 2).length;
  return [el('h1', {textContent: 'Tableau de bord'}),
    el('div', {className: 'chiffres'}, c(attente().length, 'numéros à vérifier', 'comptes', {type: 'verifier'}, true), c(R.a_verifier, 'artisans à vérifier', 'artisans', {statut: 'en_attente'}, true), c(R.sans_reponse, 'demandes sans réponse', 'demandes', {etape: 'sans'}, true),
      c(R.ouvertes, 'demandes ouvertes', 'demandes', {etape: 'publiee'}), c(R.en_ligne, 'vrais artisans en ligne', 'artisans', {statut: 'valide'}),
      c(R.comptes, `comptes, dont ${R.comptes_7j} cette semaine`, 'comptes'), c(R.demandes, `demandes, dont ${R.demandes_7j} cette semaine`, 'demandes', {etape: ''})),
    vieilles > 0 && p(`${vieilles} demande${vieilles > 1 ? 's' : ''} sans réponse depuis plus de 2 jours. Prévenez les artisans depuis l'onglet Demandes.`, 'vide'),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Artisans à recruter'}),
      R.manques.length ? el('ul', {className: 'journal'}, R.manques.map(m => el('li', {textContent: `${m.metier} à ${m.ville} : ${m.nombre} client${m.nombre > 1 ? 's' : ''} sans artisan`})))
        : p('Quand un client cherche un métier absent de sa ville, il apparaît ici.', 'note')),
    R.exemples > 0 && p(`Le site montre encore ${R.exemples} artisans d'exemple. Supprimez-les dans Réglages avant l'ouverture au public.`, 'vide')];
}

function vArtisans() {
  return [el('h1', {textContent: 'Artisans'}), ...filtrable('artisans', [['statut', Object.entries(STATUTS).map(([k, v]) => [k, v[0]]), 'Tous les états'], ['metier', METIERS, 'Tous les métiers'], ['ville', VILLES, 'Toutes les villes']],
    f => artisans.filter(a => (exemples || !a.exemple) && (!f.statut || a.statut === f.statut) && (!f.metier || a.metier === f.metier) && (!f.ville || a.ville === f.ville) && contient(f.q, a.nom, a.nom_complet, a.telephone, a.email, a.quartier, a.presentation)),
    a => el('article', {className: 'item'}, el('div', {className: 'haut'}, el('h3', {textContent: a.nom}), a.exemple && tag('Exemple'), a.bloque && tag('Compte bloqué', 'ko'), tag(...STATUTS[a.statut])),
      p(`${a.metier}, ${lieu(a)}. ${a.experience} ans d'expérience, déplacement ${a.deplacement_dh} DH`), el('p', {}, contact(a.nom_complet, a.telephone)),
      p(`Inscrit ${age(a.cree_le)}` + (a.statut === 'valide' ? `. Score ${a.score}/100, ${a.chantiers_notes} avis` : ''), 'note'),
      a.motif && p('Motif : ' + a.motif, 'note'), a.note_interne && p('Note interne : ' + a.note_interne, 'note'),
      el('div', {className: 'act'}, btn(a.statut === 'en_attente' ? 'Vérifier' : 'Vérifications', () => verifier(a)), btn('Modifier la fiche', () => modifier(a), 'alt'))),
    'Aucun artisan ici.')];
}

function verifier(a) {
  const id = coche('Identité contrôlée (CIN), 15 points', a.identite_verifiee), me = coche('Métier vérifié : diplôme, carte ou test, 15 points', a.metier_verifie), re = coche('Références d\'anciens clients appelées, 10 points', a.references_verifiees);
  const mo = el('textarea', {maxLength: 300, value: a.motif});
  const envoi = (statut, message) => () => {
    if (statut === 'valide' && !id.i.checked) throw new Error('Contrôlez d\'abord l\'identité : le site promet aux clients qu\'elle est vérifiée.');
    if (statut === 'refuse' && mo.value.trim().length < 5) throw new Error('Écrivez le motif : l\'artisan le verra dans son compte.');
    return agir('verifier_artisan', {p_artisan: a.id, p_statut: statut, p_identite: id.i.checked, p_metier: me.i.checked, p_references: re.i.checked, p_motif: mo.value.trim()}, message);
  };
  fenetre(a.nom, p(`${a.metier}, ${lieu(a)}. ${a.experience} ans d'expérience`), el('p', {}, contact(a.nom_complet, a.telephone)), a.presentation && p(a.presentation),
    el('fieldset', {}, el('legend', {textContent: 'Ce que vous avez vérifié'}), id.l, me.l, re.l),
    p('Ne gardez pas de photo de CIN ici : notez seulement que vous l\'avez vue.', 'note'),
    champ('Motif, si vous refusez ou retirez la fiche', mo, 'Visible par l\'artisan dans son compte.'), p('', 'msg'),
    el('div', {className: 'act'}, btn(a.statut === 'valide' ? 'Enregistrer' : 'Mettre en ligne', envoi('valide', 'Artisan en ligne')), btn(a.statut === 'valide' ? 'Retirer du site' : 'Refuser', envoi('refuse', 'Fiche hors ligne'), 'non'), fermer()));
}

function modifier(a) {
  const no = el('input', {value: a.nom, maxLength: 40}), me = liste(METIERS, a.metier), vi = liste(VILLES, a.ville), qu = el('select'), zq = champ('Quartier', qu),
    ex = el('input', {type: 'number', min: 0, max: 60, value: a.experience}), de = el('input', {type: 'number', min: 0, max: 5000, value: a.deplacement_dh}), pr = el('textarea', {value: a.presentation, maxLength: 300}), nt = el('textarea', {value: a.note_interne, maxLength: 1000});
  const quartiers = () => { const q = QUARTIERS[vi.value]; zq.hidden = !q; qu.replaceChildren(new Option('Non précisé', ''), ...Object.entries(q || {}).map(([s, l]) => { const g = el('optgroup', {label: s}); g.append(new Option(s + ', autre quartier', s + '|'), ...l.map(x => new Option(x, s + '|' + x))); return g; })); };
  quartiers(); qu.value = a.secteur ? `${a.secteur}|${a.quartier || ''}` : ''; if (qu.selectedIndex < 0) qu.value = ''; vi.onchange = quartiers;
  fenetre('Modifier la fiche', champ('Nom affiché', no), el('div', {className: 'deux'}, champ('Métier', me), champ('Ville', vi), zq, champ('Années d\'expérience', ex), champ('Déplacement en DH', de)), champ('Présentation', pr),
    champ('Note interne', nt, 'Visible seulement par les administrateurs.'), p('', 'msg'), el('div', {className: 'act'}, btn('Enregistrer', () => {
      const [s = '', q = ''] = qu.value.split('|');
      if (no.value.trim().length < 2) throw new Error('Écrivez un nom.');
      if (!ex.reportValidity() || !de.reportValidity()) return;
      return agir('admin_modifier_artisan', {p_artisan: a.id, p_nom: no.value.trim(), p_metier: me.value, p_ville: vi.value, p_secteur: s, p_quartier: q, p_experience: +ex.value, p_deplacement: +de.value, p_presentation: pr.value.trim(), p_note: nt.value.trim()}, 'Fiche enregistrée');
    }), fermer()));
}

// Tant que le site n'envoie pas d'alerte, l'administrateur prévient les artisans depuis son WhatsApp.
function prevenir(d) {
  const l = artisans.filter(a => !a.exemple && a.statut === 'valide' && a.metier === d.metier && a.ville === d.ville);
  const texte = `Nouvelle demande sur Anam3ak : ${d.metier}, ${lieu(d)}. « ${d.description} » Répondez avec votre prix : https://askali11.github.io/anam3ak/#chantiers`;
  fenetre('Prévenir les artisans', p(d.client_verifie ? `${d.metier}, ${d.ville}. Le message est déjà écrit, il reste à l'envoyer.` : 'Vérifiez d\'abord le numéro du client : les artisans ne voient pas encore cette demande.'),
    d.client_verifie && (l.length ? el('div', {className: 'liste'}, l.map(a => el('div', {className: 'item'}, el('h3', {textContent: a.nom}),
      el('a', {className: 'btn', target: '_blank', rel: 'noopener', textContent: 'Écrire sur WhatsApp', href: `https://wa.me/${inter(a.telephone)}?text=${encodeURIComponent(texte)}`}))))
      : p('Aucun artisan vérifié pour ce métier dans cette ville. Il faut en recruter un.', 'vide')), el('div', {className: 'act'}, fermer()));
}
function vDemandes() {
  return [el('h1', {textContent: 'Demandes de travaux'}), ...filtrable('demandes', [['etape', [['sans', 'Sans réponse'], ...Object.entries(ETAPES)], 'Toutes les étapes']],
    f => demandes.filter(d => (!f.etape || (f.etape === 'sans' ? d.etape === 'publiee' && !d.reponses : d.etape === f.etape)) && contient(f.q, d.metier, d.ville, d.quartier, d.description, d.client, d.artisan, d.client_tel)),
    d => el('article', {className: 'item'}, el('div', {className: 'haut'}, el('h3', {textContent: `${d.metier}, ${lieu(d)}`}), d.exemple && tag('Exemple'), !d.client_verifie && !d.exemple && tag('Client non vérifié', 'att'), tag(ETAPES[d.etape], d.etape === 'notee' ? 'ok' : '')),
      p(d.description), el('p', {}, contact('Client ' + d.client, d.client_tel)), d.artisan && el('p', {}, contact('Artisan ' + d.artisan, d.artisan_tel)), p(`Publiée ${age(d.cree_le)}. ${d.delai}. ${d.reponses} réponse${d.reponses > 1 ? 's' : ''}` + (d.budget_dh ? `. Budget : ${d.budget_dh} DH` : ''), 'note'),
      d.etape !== 'notee' && el('div', {className: 'act'}, d.etape === 'publiee' && !d.exemple && btn('Prévenir les artisans', () => prevenir(d)), d.etape === 'acceptee' && btn('Rouvrir aux autres artisans', () => confirmer('Rouvrir cette demande ?', `${d.artisan} ne sera plus choisi. Le client pourra choisir une autre réponse.`, 'Oui, rouvrir', () => agir('admin_liberer_demande', {p_demande: d.id}, 'Demande rouverte')), 'alt'),
        btn('Supprimer', () => confirmer('Supprimer cette demande ?', 'À utiliser pour un message abusif ou un doublon. C\'est définitif.', 'Oui, supprimer', () => agir('admin_supprimer_demande', {p_demande: d.id}, 'Demande supprimée')), 'non'))),
    'Aucune demande ici.')];
}

function vAvis() {
  return [el('h1', {textContent: 'Avis des clients'}), p('Un avis masqué disparaît du site et ne compte plus dans le score. Masquez seulement les insultes, les faux avis ou les données personnelles, pas une mauvaise note sincère.', 'note'),
    ...filtrable('avis', [['vu', [['non', 'Affichés'], ['oui', 'Masqués']], 'Tous les avis']], f => avis.filter(a => (!f.vu || a.masque === (f.vu === 'oui')) && contient(f.q, a.artisan, a.client, a.commentaire)),
      a => el('article', {className: 'item' + (a.masque ? ' gris' : '')}, el('div', {className: 'haut'}, el('h3', {textContent: `${((a.qualite + a.ponctualite + a.prix_respecte + a.proprete) / 4).toFixed(1).replace('.', ',')}/5 pour ${a.artisan}`}), a.exemple && tag('Exemple'), a.masque && tag('Masqué', 'ko')),
        p(a.commentaire || 'Sans commentaire'), p(`Par ${a.client}, ${age(a.cree_le)}. Qualité ${a.qualite}, ponctualité ${a.ponctualite}, prix ${a.prix_respecte}, propreté ${a.proprete}`, 'note'),
        el('div', {className: 'act'}, a.masque ? btn('Afficher de nouveau', () => agir('admin_masquer_avis', {p_demande: a.demande_id, p_masque: false}, 'Avis affiché'), 'alt') : btn('Masquer', () => confirmer('Masquer cet avis ?', 'Il ne sera plus visible et le score de l\'artisan sera recalculé. Vous pourrez l\'afficher de nouveau.', 'Oui, masquer', () => agir('admin_masquer_avis', {p_demande: a.demande_id, p_masque: true}, 'Avis masqué')), 'non'))),
      'Aucun avis ici.')];
}

// Comptes dont le numéro WhatsApp reste à vérifier.
const attente = () => comptes.filter(c => c.telephone && !c.exemple && !c.admin && !c.bloque && !c.tel_verifie);
function envoyerCode(c) {
  const z = el('div', {className: 'pile'});
  fenetre('Vérifier le numéro de ' + c.nom, p(`Un code à 6 chiffres va être créé pour le ${c.telephone}. Envoyez-le depuis votre WhatsApp : la personne le tape sur le site, et son numéro est vérifié.`), z, p('', 'msg'),
    el('div', {className: 'act'}, btn(c.code_envoye ? 'Créer un nouveau code' : 'Créer le code', async () => {
      const code = await API.rpc('admin_code_numero', {p_compte: c.id});
      z.replaceChildren(p('Code : ' + code), el('a', {className: 'btn', target: '_blank', rel: 'noopener', textContent: 'Envoyer sur WhatsApp',
        href: `https://wa.me/${inter(c.telephone)}?text=${encodeURIComponent(`Bonjour ${c.nom}, votre code Anam3ak est ${code}. Tapez-le sur https://askali11.github.io/anam3ak/#compte dans les 24 heures. Ne le donnez à personne.`)}`}), p('Valable 24 heures, 5 essais au plus.', 'note'));
      await charger();
    }), fermer()));
}
function vComptes() {
  return [el('h1', {textContent: 'Comptes'}), ...filtrable('comptes', [['type', [['client', 'Clients'], ['artisan', 'Artisans'], ['verifier', 'Numéro à vérifier'], ['bloque', 'Bloqués']], 'Tous les comptes']],
    f => comptes.filter(c => (!f.type || (f.type === 'bloque' ? c.bloque : f.type === 'verifier' ? attente().includes(c) : f.type === 'artisan' ? c.artisan : !c.artisan)) && contient(f.q, c.nom, c.telephone, c.email)),
    c => el('article', {className: 'item'}, el('div', {className: 'haut'}, el('h3', {textContent: c.nom}), c.exemple && tag('Exemple'), c.admin && tag('Administrateur', 'ok'), c.tel_verifie && !c.admin ? !essai && !c.exemple && tag('Vérifié', 'ok') : !c.admin && !c.exemple && tag(c.code_envoye ? 'Code envoyé' : 'Numéro à vérifier', 'att'), c.artisan && tag(c.artisan), c.trophee && tag('Parrain ' + c.trophee), c.bloque && tag('Bloqué', 'ko')),
      el('p', {}, contact(c.email || 'Téléphone', c.telephone)), p(`Inscrit le ${date(c.cree_le)}. ${c.demandes} demande${c.demandes > 1 ? 's' : ''}, ${c.filleuls} filleul${c.filleuls > 1 ? 's' : ''} validé${c.filleuls > 1 ? 's' : ''}`, 'note'),
      !c.admin && el('div', {className: 'act'}, attente().includes(c) && btn(c.code_envoye ? 'Renvoyer un code' : 'Envoyer le code', () => envoyerCode(c)), c.bloque ? btn('Débloquer', () => agir('admin_bloquer', {p_compte: c.id, p_bloque: false}, c.artisan ? 'Compte débloqué. Remettez sa fiche en ligne dans Artisans' : 'Compte débloqué'), 'alt')
        : btn('Bloquer', () => confirmer(`Bloquer ${c.nom} ?`, 'Cette personne ne pourra plus publier de demande, ni répondre, ni noter, ni changer sa fiche. Si c\'est un artisan, il est retiré du site.', 'Oui, bloquer', () => agir('admin_bloquer', {p_compte: c.id, p_bloque: true}, 'Compte bloqué')), 'non'))),
    'Aucun compte ici.')];
}

function vReglages() {
  const s = paliers.map(x => el('input', {type: 'number', min: 1, max: 10000, value: x.seuil, required: true})), m = el('input', {type: 'email', placeholder: 'nom@exemple.com', autocomplete: 'off'});
  const nw = el('input', {type: 'tel', value: numeroSite && '+' + numeroSite, placeholder: '06 00 00 00 00', autocomplete: 'off'});
  return [el('h1', {textContent: 'Réglages'}),
    el('section', {}, el('h2', {textContent: 'Mon mot de passe'}), btn('Changer mon mot de passe', changerMdp, 'alt')),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Mode essai'}), p(essai ? 'Actif : n\'importe qui peut s\'inscrire, sans vérification de l\'e-mail ni du numéro. À arrêter avant l\'ouverture au public.' : 'Arrêté : chaque nouvel utilisateur reçoit un code à 6 chiffres par e-mail.', 'note'),
      el('div', {className: 'act'}, essai ? btn('Arrêter le mode essai', () => confirmer('Arrêter le mode essai ?', 'À faire quand l\'envoi des codes par e-mail est configuré dans Supabase. Les comptes créés pendant l\'essai perdent l\'accès.', 'Oui, arrêter', () => agir('admin_essai', {p_actif: false}, 'Mode essai arrêté')))
        : btn('Activer le mode essai', () => confirmer('Activer le mode essai ?', 'Les nouveaux comptes auront accès au site sans aucune vérification.', 'Oui, activer', () => agir('admin_essai', {p_actif: true}, 'Mode essai activé')), 'alt'))),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Vérification gratuite par message reçu'}), p(numeroSite ? `Active : chaque nouvel utilisateur envoie son code au +${numeroSite}, et son compte se valide tout seul.` : 'Arrêtée. À activer quand le numéro d\'Anam3ak est branché chez Meta et qu\'un message de test est bien arrivé.', 'note'),
      champ('Numéro WhatsApp d\'Anam3ak', nw, 'Laissez vide pour revenir aux codes envoyés à la main.'), el('div', {className: 'act'}, btn('Enregistrer le numéro', () => agir('admin_numero_whatsapp', {p_numero: nw.value.trim() && inter(nw.value)}, 'Numéro enregistré')))),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Envoi des codes WhatsApp'}), p(whatsapp ? 'Automatique : le code part tout seul avec le compte Meta.' : 'À la main : vous envoyez chaque code depuis votre WhatsApp, dans Comptes.', 'note'),
      el('div', {className: 'act'}, whatsapp ? btn('Revenir à l\'envoi à la main', () => confirmer('Revenir à l\'envoi à la main ?', 'Les numéros déjà vérifiés le restent. Dans Supabase, désactivez aussi la confirmation des téléphones.', 'Oui, revenir', () => agir('admin_whatsapp', {p_actif: false}, 'Envoi à la main')), 'non')
        : btn('Passer à l\'envoi automatique', async () => {
          const s = await API.reglagesAuth();
          if (!s.external?.phone || s.phone_autoconfirm) throw new Error('Pas encore possible : il faut d\'abord le compte Meta et la confirmation des téléphones dans Supabase.');
          confirmer('Passer à l\'envoi automatique ?', 'À faire seulement quand un vrai code est déjà arrivé sur un téléphone : sinon, plus personne ne pourra s\'inscrire.', 'Oui, activer', () => agir('admin_whatsapp', {p_actif: true}, 'Envoi automatique activé'));
        }, 'alt'))),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Trophées de parrainage'}), p('Nombre de filleuls validés pour gagner chaque trophée.', 'note'), el('div', {className: 'deux'}, paliers.map((x, i) => champ(x.trophee, s[i]))),
      el('div', {className: 'act'}, btn('Enregistrer les trophées', () => { if (s.every(i => i.reportValidity())) return agir('admin_paliers', {p_bronze: +s[0].value, p_argent: +s[1].value, p_or: +s[2].value, p_diamant: +s[3].value}, 'Trophées enregistrés'); }))),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Administrateurs'}), p('Un administrateur voit les téléphones de tout le monde. Donnez cet accès à très peu de personnes.', 'note'),
      el('div', {className: 'liste'}, equipe.admins.map(a => el('div', {className: 'item'}, el('div', {className: 'haut'}, el('h3', {textContent: a.email}), a.moi ? tag('Vous', 'ok') : btn('Retirer', () => confirmer(`Retirer l'accès de ${a.email} ?`, 'Son compte reste sur le site, sans accès à l\'administration.', 'Oui, retirer', () => agir('admin_retirer_admin', {p_compte: a.id}, 'Accès retiré')), 'non'))))),
      champ('E-mail de la personne à ajouter', m, 'Elle doit d\'abord créer son compte sur le site.'),
      el('div', {className: 'act'}, btn('Ajouter un administrateur', () => { const e = m.value.trim(); if (!e || !m.reportValidity()) throw new Error('Écrivez son e-mail.'); confirmer(`Donner l'accès à ${e} ?`, 'Cette personne pourra tout voir et tout modifier dans l\'administration.', 'Oui, donner l\'accès', () => agir('admin_ajouter_admin', {p_email: e}, 'Administrateur ajouté')); }, 'alt'))),
    el('section', {className: 'bloc'}, el('h2', {textContent: 'Données d\'exemple'}), R.exemples ? p(`${R.exemples} artisans inventés sont encore visibles sur le site. À supprimer avant l'ouverture au public.`) : p('Il n\'y a plus de données d\'exemple.', 'note'),
      R.exemples > 0 && el('div', {className: 'act'}, btn('Supprimer toutes les données d\'exemple', () => confirmer('Supprimer toutes les données d\'exemple ?', 'Les artisans, clients, demandes et avis inventés seront effacés pour toujours. Les vrais comptes ne changent pas.', 'Tout supprimer', async () => { exemples = false; await agir('admin_supprimer_exemples', {}, 'Exemples supprimés'); }, 'SUPPRIMER'), 'non')))];
}

// L'ancien mot de passe est redemandé : une session laissée ouverte ne suffit pas pour prendre le compte.
function changerMdp() {
  const c = a => el('input', {type: 'password', autocomplete: a}), ancien = c('current-password'), neuf = c('new-password'), encore = c('new-password');
  fenetre('Changer mon mot de passe', p('Compte : ' + API.user.email, 'note'), champ('Mot de passe actuel', ancien),
    champ('Nouveau mot de passe', neuf, 'Au moins 12 caractères. Trois ou quatre mots sans rapport entre eux sont faciles à retenir.'), champ('Répétez le nouveau mot de passe', encore), p('', 'msg'),
    el('div', {className: 'act'}, btn('Changer le mot de passe', async () => {
      if (neuf.value.length < 12) throw new Error('Le nouveau mot de passe doit avoir au moins 12 caractères.');
      if (neuf.value !== encore.value) throw new Error('Les deux nouveaux mots de passe sont différents.');
      if (neuf.value === ancien.value) throw new Error('Choisissez un mot de passe différent de l\'ancien.');
      await API.connexion(API.user.email || '+' + API.user.phone, ancien.value).catch(e => { throw e.status === 400 ? new Error('Le mot de passe actuel est incorrect.') : e; });
      await API.motDePasse(neuf.value); dlg.close(); dlg.replaceChildren(); toast('Mot de passe changé');
    }), fermer()));
}

function vJournal() {
  return [el('h1', {textContent: 'Journal'}), p('Les 200 dernières actions des administrateurs.', 'note'), equipe.journal.length
    ? el('ul', {className: 'journal'}, equipe.journal.map(j => el('li', {}, el('b', {textContent: j.action}), j.cible && ' : ' + j.cible, p(`${j.email}, ${new Date(j.cree_le).toLocaleString('fr-FR', {dateStyle: 'medium', timeStyle: 'short'})}`, 'note'))))
    : p('Aucune action pour le moment.', 'vide')];
}

// ---------- Connexion ----------
// L'e-mail du dernier administrateur connecté est gardé sur cet appareil seulement : la page est publique, il n'y est pas écrit.
const MEMOIRE = 'anam3ak-admin-email';
function preremplir() { try { $('l-email').value ||= localStorage.getItem(MEMOIRE) || ''; } catch {} }
function sortie(message = '') { if (dlg.open) dlg.close(); $('app').hidden = $('sortir').hidden = true; $('entree').hidden = false; $('vue').replaceChildren(); $('l-msg').textContent = message; preremplir(); R = {}; artisans = demandes = avis = comptes = []; }
async function entrer() {
  if (await API.rpc('est_admin') !== true) return sortie('Ce compte n\'est pas administrateur.');
  exemples = false; R = await API.rpc('admin_resume'); exemples = R.comptes <= 1 && R.exemples > 0; // au début, il n'y a que des exemples à montrer
  try { localStorage.setItem(MEMOIRE, API.user.email || ''); } catch {}
  await charger(); $('entree').hidden = true; $('app').hidden = $('sortir').hidden = false;
}
$('login').onsubmit = e => { e.preventDefault(); const b = e.submitter; $('l-msg').textContent = ''; b.disabled = true;
  API.connexion($('l-email').value.trim(), $('l-mdp').value).then(() => { $('l-mdp').value = ''; return entrer(); }).catch(x => sortie(x.message)).finally(() => b.disabled = false); };
$('sortir').onclick = e => fais(e.currentTarget, async () => { await API.deconnexion(); sortie('Vous êtes déconnecté.'); });
preremplir();
if (API.user) entrer().catch(x => sortie(x.message));
}
