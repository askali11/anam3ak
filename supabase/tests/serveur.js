// Petit serveur local qui imite Supabase devant un vrai PostgreSQL, pour tester le site avec les vraies règles d'accès.
// Usage : PGHOST=... PGPORT=... PGUSER=postgres PGDATABASE=... node supabase/tests/serveur.js
// Les mots de passe ne sont pas protégés ici : ne jamais l'exposer sur internet.
const http = require('http'), fs = require('fs'), path = require('path'), {execFile} = require('child_process');
const racine = path.join(__dirname, '..', '..'), comptes = new Map();
// Le code WhatsApp est écrit dans le journal du serveur au lieu d'être envoyé.
const donnerCode = c => { c.code = String(Math.floor(1e5 + Math.random() * 9e5)); console.log('CODE', c.phone || c.email, c.code); };
const q = v => v === null || v === undefined ? 'null' : `'${String(v).replace(/'/g, "''")}'`;
const id = n => '"' + n.replace(/"/g, '') + '"';
const psql = sql => new Promise((ok, ko) => execFile('psql', ['-qXAt', '-v', 'ON_ERROR_STOP=1', '-c', sql], {maxBuffer: 1e8}, (e, out, err) =>
  e ? ko(new Error((err.match(/ERROR:\s+(.*)/) || [, err])[1])) : ok(out.trim())));
const en = (u, sql) => psql(`begin; set local role ${u ? 'authenticated' : 'anon'}; set local "request.jwt.claim.sub" = ${q(u || '')}; ${sql}; commit;`);
const TYPES = {'.html': 'text/html', '.js': 'text/javascript', '.svg': 'image/svg+xml', '.css': 'text/css'};

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x'), p = url.pathname;
  const dit = (c, j) => { res.writeHead(c, {'Content-Type': 'application/json'}); res.end(j === undefined ? '' : typeof j === 'string' ? j : JSON.stringify(j)); };
  let b = ''; for await (const c of req) b += c;
  const body = b ? JSON.parse(b) : {}, u = (req.headers.authorization || '').replace('Bearer ', '') || null;
  const session = c => ({access_token: c.id, refresh_token: c.id, expires_in: 3600, user: {id: c.id, email: c.email, phone: c.phone?.slice(1), phone_confirmed_at: c.verifie, user_metadata: c.data}});
  try {
    if (p === '/auth/v1/signup' && body.phone) {
      let c = comptes.get(body.phone); if (c?.verifie) return process.env.CODES ? dit(200, {id: 'x'}) : dit(422, {error_code: 'user_already_exists'});
      if (!c) { c = {id: require('crypto').randomUUID()}; await psql(`insert into auth.users (id, phone, email_confirmed_at) values (${q(c.id)}, ${q(body.phone.slice(1))}, null)`); }
      Object.assign(c, body); comptes.set(body.phone, c); 
      if (process.env.CODES) { donnerCode(c); return dit(200, {id: c.id}); }
      c.verifie = new Date().toISOString(); await psql(`update auth.users set phone_confirmed_at = now() where id = ${q(c.id)}`); return dit(200, session(c));
    }
    if (p === '/auth/v1/settings') return dit(200, {external: {phone: true}, phone_autoconfirm: !process.env.CODES});
    if (body.phone && (p === '/auth/v1/resend' || p === '/auth/v1/otp')) { const c = comptes.get(body.phone); if (!c) return dit(422, {error_code: 'otp_disabled'}); donnerCode(c); return dit(200, {}); }
    if (p === '/auth/v1/verify') {
      const c = comptes.get(body.phone || body.email); if (!c?.code || c.code !== body.token) return dit(403, {error_code: 'otp_expired'});
      c.code = null; if (c.email) { c.attend = false; await psql(`update auth.users set email_confirmed_at = now() where id = ${q(c.id)}`); return dit(200, session(c)); }
      c.verifie = new Date().toISOString(); await psql(`update auth.users set phone_confirmed_at = now() where id = ${q(c.id)}`); return dit(200, session(c));
    }
    if (p === '/functions/v1/inscription') {
      if (await psql('select public.essai_ouvert()') !== 't') return dit(403, {error_code: 'signup_disabled'});
      if (comptes.has(body.email)) return dit(400, {error_code: 'email_exists'});
      const c = {id: require('crypto').randomUUID(), ...body}; comptes.set(body.email, c);
      await psql(`insert into auth.users (id, email, email_confirmed_at) values (${q(c.id)}, ${q(c.email)}, now())`); return dit(200, {});
    }
    if (body.email && ['/auth/v1/signup', '/auth/v1/resend', '/auth/v1/recover'].includes(p) && process.env.CODES) {
      let c = comptes.get(body.email); if (!c && p !== '/auth/v1/signup') return dit(200, {});
      if (!c) { c = {id: require('crypto').randomUUID(), ...body, attend: true}; comptes.set(body.email, c); await psql(`insert into auth.users (id, email, email_confirmed_at) values (${q(c.id)}, ${q(c.email)}, null)`); }
      donnerCode(c); return dit(200, {id: 'x'});
    }
    if (p === '/auth/v1/signup') {
      if (comptes.has(body.email)) return dit(422, {error_code: 'user_already_exists'});
      const c = {id: require('crypto').randomUUID(), ...body}; comptes.set(body.email, c);
      await psql(`insert into auth.users (id, email, email_confirmed_at) values (${q(c.id)}, ${q(c.email)}, now())`);
      return dit(200, session(c));
    }
    if (p === '/auth/v1/token') {
      const c = body.refresh_token ? [...comptes.values()].find(x => x.id === body.refresh_token) : comptes.get(body.email || body.phone);
      if (c && body.phone && c.password === body.password && !c.verifie) return dit(400, {error_code: 'phone_not_confirmed'});
      if (c?.attend && c.password === body.password) return dit(400, {error_code: 'email_not_confirmed'});
      return c && (body.refresh_token || c.password === body.password) ? dit(200, session(c)) : dit(400, {error_code: 'invalid_credentials'});
    }
    if (p === '/auth/v1/user' && req.method === 'PUT') { const c = [...comptes.values()].find(x => x.id === u); c.password = body.password; return dit(200, {id: c.id}); }
    if (p === '/auth/v1/logout') return dit(204);
    if (p.startsWith('/rest/v1/rpc/')) {
      const f = p.split('/').pop(), args = Object.entries(body).map(([k, v]) => `${id(k)} => ${q(v)}`).join(', ');
      const [ens, type] = (await psql(`select proretset, prorettype::regtype from pg_proc where proname = ${q(f)}`)).split('|');
      const r = await en(u, ens === 't' ? `select coalesce(json_agg(t), '[]') from public.${id(f)}(${args}) t` : `select to_json(public.${id(f)}(${args}))`);
      return type === 'void' ? dit(204) : dit(200, r);
    }
    if (p.startsWith('/rest/v1/')) {
      const t = 'public.' + id(p.split('/').pop());
      const ou = [...url.searchParams].filter(([k]) => !['select', 'order', 'limit'].includes(k))
        .map(([k, v]) => `${id(k)}::text ${v.startsWith('neq.') ? '<>' : '='} ${q(v.slice(v.indexOf('.') + 1))}`).join(' and ') || 'true';
      const o = url.searchParams.get('order'), cols = Object.keys(body);
      if (req.method === 'GET') return dit(200, await en(u, `select coalesce(json_agg(t), '[]') from (select * from ${t} where ${ou}${o ? ' order by ' + o.replace('.', ' ') : ''}) t`));
      if (req.method === 'POST') return dit(201, await en(u, `with x as (insert into ${t} (${cols.map(id)}) values (${cols.map(c => q(body[c]))}) returning *) select json_agg(x) from x`));
      if (req.method === 'PATCH') { await en(u, `update ${t} set ${cols.map(c => `${id(c)} = ${q(body[c])}`)} where ${ou}`); return dit(204); }
      if (req.method === 'DELETE') { await en(u, `delete from ${t} where ${ou}`); return dit(204); }
    }
    const f = path.join(racine, path.normalize(p.endsWith('/') ? p + 'index.html' : p));
    if (!TYPES[path.extname(f)] || !fs.existsSync(f)) return dit(404, {message: 'introuvable'});
    res.writeHead(200, {'Content-Type': TYPES[path.extname(f)]}); res.end(fs.readFileSync(f));
  } catch (e) { dit(400, {message: e.message}); }
}).listen(process.env.PORT || 8765, '127.0.0.1');
