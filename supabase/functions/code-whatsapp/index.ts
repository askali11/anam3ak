// Envoie sur WhatsApp le code à 6 chiffres créé par Supabase Auth (« Send SMS hook »).
// Clés à ranger dans Supabase, Edge Functions > Secrets, jamais dans ce dépôt :
//   SEND_SMS_HOOK_SECRET, WHATSAPP_TOKEN, WHATSAPP_PHONE_ID
// Facultatif : WHATSAPP_MODELE, WHATSAPP_LANGUE, WHATSAPP_VERSION

const env = (n: string, defaut = '') => Deno.env.get(n) || defaut;
const octets = (b64: string) => Uint8Array.from(atob(b64), c => c.charCodeAt(0));
const reponse = (status: number, message?: string) => new Response(
  JSON.stringify(message ? {error: {http_code: status, message}} : {}), {status, headers: {'Content-Type': 'application/json'}});

// Seul Supabase Auth connaît le secret : sans signature valable et récente, rien n'est envoyé.
async function signatureValable(req: Request, corps: string) {
  const id = req.headers.get('webhook-id'), date = req.headers.get('webhook-timestamp'), signatures = req.headers.get('webhook-signature');
  const secret = env('SEND_SMS_HOOK_SECRET').replace('v1,whsec_', '');
  if (!id || !date || !signatures || !secret || !(Math.abs(Date.now() / 1000 - Number(date)) < 300)) return false;
  const cle = await crypto.subtle.importKey('raw', octets(secret), {name: 'HMAC', hash: 'SHA-256'}, false, ['verify']);
  const texte = new TextEncoder().encode(`${id}.${date}.${corps}`);
  for (const s of signatures.split(' ')) {
    const [version, valeur] = s.split(',');
    try { if (version === 'v1' && await crypto.subtle.verify('HMAC', cle, octets(valeur), texte)) return true; } catch { /* signature mal formée */ }
  }
  return false;
}

Deno.serve(async (req: Request) => {
  if (req.method !== 'POST') return reponse(405, 'Méthode refusée');
  const corps = await req.text();
  if (!await signatureValable(req, corps).catch(() => false)) return reponse(401, 'Signature refusée');

  const {user, sms} = JSON.parse(corps);
  // Lors d'un changement de numéro, le code part vers le nouveau.
  const numero = String(sms?.phone || user?.new_phone || user?.phone || '').replace(/\D/g, ''), code = String(sms?.otp ?? '');
  if (!/^\d{9,15}$/.test(numero) || !/^\d{6}$/.test(code)) return reponse(400, 'Numéro ou code incorrect');
  if (!env('WHATSAPP_TOKEN') || !env('WHATSAPP_PHONE_ID')) return reponse(500, 'WhatsApp n\'est pas encore configuré');

  const parametre = [{type: 'text', text: code}];
  try {
    const r = await fetch(`https://graph.facebook.com/${env('WHATSAPP_VERSION', 'v23.0')}/${env('WHATSAPP_PHONE_ID')}/messages`, {
      method: 'POST', signal: AbortSignal.timeout(4000),
      headers: {Authorization: `Bearer ${env('WHATSAPP_TOKEN')}`, 'Content-Type': 'application/json'},
      body: JSON.stringify({messaging_product: 'whatsapp', recipient_type: 'individual', to: numero, type: 'template', template: {
        name: env('WHATSAPP_MODELE', 'code_anam3ak'), language: {code: env('WHATSAPP_LANGUE', 'fr')},
        components: [{type: 'body', parameters: parametre}, {type: 'button', sub_type: 'url', index: '0', parameters: parametre}]}})
    });
    if (r.ok) return reponse(200);
    // On garde le numéro d'erreur de Meta, jamais le téléphone ni le code du client.
    const e = (await r.json().catch(() => null))?.error;
    console.error('WhatsApp a refusé', r.status, e?.code, e?.error_subcode, e?.type);
  } catch (e) { console.error('WhatsApp injoignable', (e as Error).name); }
  return reponse(500, 'Le code n\'a pas pu être envoyé');
});
