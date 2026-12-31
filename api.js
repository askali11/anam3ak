// Accès à Supabase, sans bibliothèque. La clé ci-dessous est la clé publique : elle est faite pour être visible,
// ce sont les règles d'accès de la base qui protègent les données. Ne jamais mettre ici la clé « secret ».
const API = (() => {
  const local = ['localhost', '127.0.0.1'].includes(location.hostname);
  const URL_ = local ? location.origin : 'https://dkaohudyhhjtbvjkyjri.supabase.co';
  const CLE = 'sb_publishable_jv3bP5GmaQBsu51vxaoEPg_052AvIkS';
  const RETOUR = location.origin + location.pathname;
  const KEY = 'anam3ak-session';
  let session = null;
  try { session = JSON.parse(localStorage.getItem(KEY)); } catch {}

  function garde(s) {
    session = s?.access_token ? {access_token: s.access_token, refresh_token: s.refresh_token,
      fin: Date.now() + (Number(s.expires_in) || 3600) * 1000, user: s.user} : null;
    try { session ? localStorage.setItem(KEY, JSON.stringify(session)) : localStorage.removeItem(KEY); } catch {}
    return session;
  }

  const MESSAGES = {
    invalid_credentials: 'Identifiant ou mot de passe incorrect',
    email_not_confirmed: 'Confirmez d\'abord votre adresse avec le lien reçu par e-mail',
    user_already_exists: 'Un compte existe déjà avec cet e-mail. Connectez-vous',
    email_exists: 'Un compte existe déjà avec cet e-mail. Connectez-vous, ou utilisez une autre adresse',
    validation_failed: 'Cette adresse e-mail n\'est pas acceptée',
    weak_password: 'Mot de passe trop faible : au moins 8 caractères, difficile à deviner',
    email_address_invalid: 'Cette adresse e-mail n\'est pas acceptée',
    email_address_not_authorized: 'L\'envoi des codes par e-mail n\'est pas encore configuré',
    over_email_send_rate_limit: 'Un code a déjà été envoyé. Attendez un peu avant d\'en demander un autre',
    signup_disabled: 'Les inscriptions sont fermées pour le moment',
    phone_not_confirmed: 'Votre numéro n\'est pas encore vérifié. Demandez un nouveau code',
    phone_exists: 'Un compte existe déjà avec ce numéro. Connectez-vous',
    otp_expired: 'Ce code est faux ou n\'est plus valable',
    otp_disabled: 'Aucun compte avec ce numéro',
    over_sms_send_rate_limit: 'Attendez une minute avant de demander un autre code',
    sms_send_failed: 'Le code n\'a pas pu être envoyé. Réessayez dans quelques minutes',
    phone_provider_disabled: 'Les inscriptions ouvrent bientôt. Revenez un peu plus tard',
    unexpected_failure: 'Le service ne répond pas. Réessayez dans quelques minutes',
    hook_timeout: 'Le code n\'a pas pu être envoyé. Réessayez dans quelques minutes',
    hook_timeout_after_retry: 'Le code n\'a pas pu être envoyé. Réessayez dans quelques minutes',
    same_password: 'Choisissez un mot de passe différent de l\'ancien'
  };

  async function appel(chemin, {method = 'GET', body, token, prefer} = {}) {
    let r;
    try {
      r = await fetch(URL_ + chemin, {method, body: body && JSON.stringify(body), headers: {
        apikey: CLE, 'Content-Type': 'application/json',
        ...(token && {Authorization: 'Bearer ' + token}), ...(prefer && {Prefer: prefer})}});
    } catch { throw new Error('Connexion impossible. Vérifiez votre réseau et réessayez'); }
    const t = await r.text(); let j = null;
    try { j = t ? JSON.parse(t) : null; } catch {}
    if (!r.ok) {
      const e = new Error(MESSAGES[j?.error_code] || j?.message || j?.msg || 'Une erreur est survenue. Réessayez');
      e.status = r.status; e.code = j?.error_code; throw e;
    }
    return j;
  }

  let enCours = null;
  async function jeton() {
    if (!session) return null;
    if (session.fin - Date.now() > 60000) return session.access_token;
    enCours ??= appel('/auth/v1/token?grant_type=refresh_token', {method: 'POST', body: {refresh_token: session.refresh_token}})
      .then(garde, e => { if (e.status) garde(null); throw e.status ? new Error('Votre session a expiré. Reconnectez-vous') : e; })
      .finally(() => { enCours = null; });
    return (await enCours).access_token;
  }
  const rest = async (chemin, o) => appel('/rest/v1/' + chemin, {...o, token: await jeton()});

  return {
    get user() { return session?.user || null; },
    lire: chemin => rest(chemin),
    ajouter: (table, ligne) => rest(table, {method: 'POST', body: ligne, prefer: 'return=representation'}).then(l => l[0]),
    modifier: (filtre, champs) => rest(filtre, {method: 'PATCH', body: champs}),
    supprimer: filtre => rest(filtre, {method: 'DELETE'}),
    rpc: (nom, args = {}) => rest('rpc/' + nom, {method: 'POST', body: args}),
    // L'identifiant est un e-mail, ou un numéro au format international.
    connexion: (qui, password) => appel('/auth/v1/token?grant_type=password', {method: 'POST', body: {[qui.includes('@') ? 'email' : 'phone']: qui, password}}).then(garde),
    // Le code à 6 chiffres est créé et comparé par Supabase : le site ne le connaît jamais.
    inscriptionTel: (phone, password, data) => appel('/auth/v1/signup', {method: 'POST', body: {phone, password, data, channel: 'sms'}}).then(garde),
    inscription: (email, password, data) => appel('/auth/v1/signup?redirect_to=' + encodeURIComponent(RETOUR), {method: 'POST', body: {email, password, data}}).then(garde),
    // Mode essai : l'adresse n'est pas vérifiée.
    inscriptionEssai: (email, password, data) => appel('/functions/v1/inscription', {method: 'POST', body: {email, password, data}}),
    renvoyerCodeEmail: (email, oubli) => oubli ? appel('/auth/v1/recover', {method: 'POST', body: {email}}) : appel('/auth/v1/resend', {method: 'POST', body: {type: 'signup', email}}),
    verifierCodeEmail: (email, token, oubli) => appel('/auth/v1/verify', {method: 'POST', body: {type: oubli ? 'recovery' : 'signup', email, token}}).then(garde),
    envoyerCode: (phone, nouveau) => nouveau ? appel('/auth/v1/resend', {method: 'POST', body: {type: 'sms', phone}})
      : appel('/auth/v1/otp', {method: 'POST', body: {phone, create_user: false, channel: 'sms'}}),
    verifierCode: (phone, token) => appel('/auth/v1/verify', {method: 'POST', body: {type: 'sms', phone, token}}).then(garde),
    oubli: email => appel('/auth/v1/recover?redirect_to=' + encodeURIComponent(RETOUR), {method: 'POST', body: {email}}),
    reglagesAuth: () => appel('/auth/v1/settings'),
    motDePasse: async password => appel('/auth/v1/user', {method: 'PUT', body: {password}, token: await jeton()}),
    async deconnexion() {
      const t = await jeton().catch(() => null); garde(null);
      if (t) await appel('/auth/v1/logout?scope=local', {method: 'POST', token: t}).catch(() => {});
    },
    // Lien reçu par e-mail : Supabase revient avec la session dans l'adresse. Renvoie 'signup', 'recovery', ou une erreur.
    async retourEmail() {
      const p = new URLSearchParams(location.hash.slice(1));
      if (!p.has('access_token') && !p.has('error_description')) return null;
      history.replaceState(null, '', location.pathname);
      if (p.has('error_description')) throw new Error('Ce lien n\'est plus valable. Demandez-en un nouveau');
      const user = await appel('/auth/v1/user', {token: p.get('access_token')});
      garde({...Object.fromEntries(p), user});
      return p.get('type');
    }
  };
})();
