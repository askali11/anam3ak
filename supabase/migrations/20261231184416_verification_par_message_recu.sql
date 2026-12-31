-- Vérification gratuite : c'est l'utilisateur qui envoie son code sur WhatsApp au numéro d'Anam3ak.
-- WhatsApp garantit le numéro de l'expéditeur ; la fonction « whatsapp-recu » reçoit le message et valide le compte.
-- Tant que « numero_whatsapp » est vide, les codes continuent d'être envoyés à la main.

alter table public.reglages add column numero_whatsapp text check (numero_whatsapp ~ '^[1-9][0-9]{8,14}$');

create table public.codes_a_envoyer (
  compte uuid primary key references public.profils (id) on delete cascade,
  code text not null,
  expire_le timestamptz not null
);
alter table public.codes_a_envoyer enable row level security;
revoke all on public.codes_a_envoyer from public, anon, authenticated;

-- Le code à envoyer pour le compte connecté, ou rien s'il n'y a rien à vérifier. Le même code reste valable 24 heures.
create function public.code_a_envoyer() returns text
language plpgsql security definer set search_path = '' as $$
declare v_code text;
begin
  if (select numero_whatsapp from public.reglages) is null or public.numero_ok(auth.uid())
    or not exists (select 1 from public.profils p join auth.users u on u.id = p.id where p.id = auth.uid() and not p.bloque and nullif(u.phone, '') is not null) then return null; end if;
  v_code := (('x' || substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 8))::bit(32)::bigint % 900000 + 100000)::text;
  insert into public.codes_a_envoyer as c values (auth.uid(), v_code, now() + interval '24 hours')
    on conflict (compte) do update set code = case when c.expire_le > now() + interval '1 hour' then c.code else excluded.code end,
      expire_le = case when c.expire_le > now() + interval '1 hour' then c.expire_le else excluded.expire_le end
    returning code into v_code;
  return v_code;
end $$;

-- Appelée seulement par la fonction « whatsapp-recu », après contrôle de la signature de Meta.
create function public.message_whatsapp_recu(p_numero text, p_texte text) returns boolean
language plpgsql security definer set search_path = '' as $$
declare v_compte uuid;
begin
  delete from public.codes_a_envoyer c using auth.users u, public.profils p
    where u.id = c.compte and p.id = c.compte and not p.bloque and c.expire_le > now()
      and ltrim(u.phone, '+') = p_numero and p_texte ~ ('(^|[^0-9])' || c.code || '([^0-9]|$)')
    returning c.compte into v_compte;
  if v_compte is null then return false; end if;
  update public.profils set numero_verifie = true where id = v_compte;
  delete from public.codes_numero where compte = v_compte;
  return true;
end $$;

create function public.admin_numero_whatsapp(p_numero text) returns void
language plpgsql security definer set search_path = '' as $$
declare v text := nullif(regexp_replace(coalesce(p_numero, ''), '[^0-9]', '', 'g'), '');
begin
  perform public.exiger_admin();
  if v !~ '^[1-9][0-9]{8,14}$' then raise exception 'Ce numéro est incorrect'; end if;
  update public.reglages set numero_whatsapp = v where seul;
  perform public.noter_journal(case when v is null then 'Vérification par message WhatsApp arrêtée' else 'Vérification par message WhatsApp activée' end, coalesce('+' || v, ''));
end $$;

revoke all on function public.code_a_envoyer(), public.message_whatsapp_recu(text, text), public.admin_numero_whatsapp(text) from public, anon, authenticated;
grant execute on function public.code_a_envoyer(), public.admin_numero_whatsapp(text) to authenticated;
grant execute on function public.message_whatsapp_recu(text, text) to service_role;
