// Reçoit les messages WhatsApp envoyés au numéro d'Anam3ak et valide le compte de l'expéditeur si son code est le bon.
// Clé à ranger dans Supabase, Edge Functions > Secrets, jamais dans ce dépôt : WHATSAPP_APP_SECRET (« clé secrète » de l'application Meta).
// Facultatif, pour répondre « Numéro vérifié » : WHATSAPP_TOKEN.

const env = (n: string, defaut = '') => Deno.env.get(n) || defaut;
// Ce mot sert seulement à brancher Meta la première fois. Il n'ouvre aucun droit : chaque message doit être signé.
const MOT = 'anam3ak';

async function signatureValable(req: Request, corps: Uint8Array) {
  const s = /^sha256=([0-9a-f]{64})$/.exec(req.headers.get('x-hub-signature-256') || ''), secret = env('WHATSAPP_APP_SECRET');
  if (!s || !secret) return false;
  const cle = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret), {name: 'HMAC', hash: 'SHA-256'}, false, ['verify']);
  return crypto.subtle.verify('HMAC', cle, Uint8Array.from(s[1].match(/../g)!, x => parseInt(x, 16)), corps);
}

async function valider(numero: string, texte: string): Promise<boolean> {
  const cle = env('SUPABASE_SERVICE_ROLE_KEY');
  const r = await fetch(env('SUPABASE_URL') + '/rest/v1/rpc/message_whatsapp_recu', {method: 'POST',
    headers: {apikey: cle, Authorization: `Bearer ${cle}`, 'Content-Type': 'application/json'}, body: JSON.stringify({p_numero: numero, p_texte: texte})});
  if (!r.ok) throw new Error('Base ' + r.status);
  return await r.json() === true;
}

async function repondre(de: string, a: string) {
  if (!env('WHATSAPP_TOKEN')) return;
  const r = await fetch(`https://graph.facebook.com/${env('WHATSAPP_VERSION', 'v25.0')}/${de}/messages`, {method: 'POST', signal: AbortSignal.timeout(4000),
    headers: {Authorization: `Bearer ${env('WHATSAPP_TOKEN')}`, 'Content-Type': 'application/json'},
    body: JSON.stringify({messaging_product: 'whatsapp', to: a, type: 'text', text: {body: 'Votre numéro est vérifié. Vous pouvez revenir sur Anam3ak.'}})}).catch(() => null);
  if (!r?.ok) console.error('Réponse WhatsApp non envoyée', r?.status);
}

Deno.serve(async (req: Request) => {
  if (req.method === 'GET') {
    const p = new URL(req.url).searchParams, defi = p.get('hub.challenge') || '';
    return p.get('hub.mode') === 'subscribe' && p.get('hub.verify_token') === MOT && /^\w{1,200}$/.test(defi)
      ? new Response(defi, {headers: {'Content-Type': 'text/plain'}}) : new Response('Refusé', {status: 403});
  }
  if (req.method !== 'POST') return new Response('Refusé', {status: 405});
  const corps = new Uint8Array(await req.arrayBuffer());
  if (!await signatureValable(req, corps)) return new Response('Signature refusée', {status: 401});
  try {
    const j = JSON.parse(new TextDecoder().decode(corps));
    for (const v of (j.entry || []).flatMap((e: any) => e.changes || []).map((c: any) => c.value || {})) for (const m of v.messages || []) {
      const texte = m.text?.body;
      if (m.type !== 'text' || !/\d{6}/.test(texte || '')) continue;
      // Un compte WhatsApp avec nom d'utilisateur peut cacher son numéro : il faut alors un code envoyé à la main.
      if (!/^\d{9,15}$/.test(m.from || '')) { console.warn('Message sans numéro : vérification à faire à la main'); continue; }
      if (await valider(m.from, texte.slice(0, 1000))) await repondre(v.metadata?.phone_number_id, m.from);
    }
  } catch (e) { console.error('Message non traité', (e as Error).message); return new Response('Erreur', {status: 500}); } // Meta renverra le message
  return new Response('OK');
});
