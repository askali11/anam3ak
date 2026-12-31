// Crée un compte par e-mail et mot de passe sans vérifier l'adresse, seulement quand le mode essai est actif.
const env = (n: string) => Deno.env.get(n) || '';
const ENTETES = {'Access-Control-Allow-Origin': 'https://askali11.github.io', 'Access-Control-Allow-Headers': 'apikey, content-type, authorization', 'Content-Type': 'application/json'};
const reponse = (status: number, j: unknown = {}) => new Response(JSON.stringify(j), {status, headers: ENTETES});
const base = (chemin: string, corps: unknown) => fetch(env('SUPABASE_URL') + chemin, {method: 'POST', body: JSON.stringify(corps),
  headers: {apikey: env('SUPABASE_SERVICE_ROLE_KEY'), Authorization: 'Bearer ' + env('SUPABASE_SERVICE_ROLE_KEY'), 'Content-Type': 'application/json'}});

Deno.serve(async (req: Request) => {
  if (req.method === 'OPTIONS') return new Response(null, {status: 204, headers: ENTETES});
  if (req.method !== 'POST') return reponse(405);
  try {
    const {email, password, data} = await req.json().catch(() => ({}));
    const t = (v: unknown, max: number) => typeof v === 'string' && v.length <= max ? v.trim() : '';
    const e = t(email, 200).toLowerCase(), nom = t(data?.nom, 60), telephone = t(data?.telephone, 20), parrain = t(data?.parrain, 7);
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e)) return reponse(400, {error_code: 'email_address_invalid'});
    if (typeof password !== 'string' || password.length < 8 || password.length > 72) return reponse(400, {error_code: 'weak_password'});
    if (nom.length < 2 || !/^\+[1-9]\d{8,14}$/.test(telephone)) return reponse(400, {message: 'Nom ou téléphone incorrect'});
    const o = await base('/rest/v1/rpc/essai_ouvert', {});
    if (!o.ok || await o.json() !== true) return reponse(403, {error_code: 'signup_disabled'});
    const r = await base('/auth/v1/admin/users', {email: e, password, email_confirm: true, app_metadata: {essai: true}, user_metadata: {nom, telephone, ...(parrain && {parrain})}});
    if (r.ok) return reponse(200);
    const code = (await r.json().catch(() => null))?.error_code;
    console.error('Compte refusé', r.status, code);
    return reponse(r.status < 500 ? 400 : 500, {error_code: code || 'unexpected_failure'});
  } catch (x) { console.error('Erreur', (x as Error).name); return reponse(500, {error_code: 'unexpected_failure'}); }
});
