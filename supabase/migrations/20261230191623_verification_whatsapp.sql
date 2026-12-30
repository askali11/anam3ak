-- Vérification du numéro par un code reçu sur WhatsApp.
-- Tant que « whatsapp » est faux, l'inscription se fait par e-mail comme avant.
-- Une fois vrai, seul un numéro confirmé par le code donne accès à l'annuaire et aux demandes.

create table public.reglages (
  seul boolean primary key default true check (seul),
  whatsapp boolean not null default false
);
insert into public.reglages default values;
alter table public.reglages enable row level security;
revoke all on public.reglages from public, anon, authenticated;
grant select on public.reglages to anon, authenticated;
create policy "lire les réglages" on public.reglages for select to anon, authenticated using (true);

create or replace function public.compte_verifie() returns boolean
language sql stable security definer set search_path = '' as $$
  select (public.est_admin() or exists (select 1 from auth.users u where u.id = auth.uid() and (u.phone_confirmed_at is not null
      or (u.email_confirmed_at is not null and not (select whatsapp from public.reglages)))))
    and not exists (select 1 from public.profils where id = auth.uid() and bloque);
$$;

create or replace function public.refuser_compte_bloque() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.profils where id = auth.uid() and bloque) then
    raise exception 'Votre compte est bloqué. Contactez Anam3ak';
  end if;
  if auth.uid() is not null and (select whatsapp from public.reglages) and not public.compte_verifie() then
    raise exception 'Vérifiez d''abord votre numéro WhatsApp';
  end if;
  return new;
end $$;

-- Un numéro vérifié est celui du profil : on ne peut pas en afficher un autre.
create function public.garder_numero_verifie() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_tel text;
begin
  select '+' || ltrim(phone, '+') into v_tel from auth.users where id = new.id and phone_confirmed_at is not null;
  if v_tel is not null then new.telephone := v_tel; end if;
  return new;
end $$;
create trigger profils_numero before insert or update of telephone on public.profils for each row execute function public.garder_numero_verifie();

create or replace function public.admin_comptes(p_exemples boolean default false) returns json
language plpgsql stable security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select p.id, p.nom, p.telephone, p.bloque, p.exemple, p.cree_le, u.email, u.phone_confirmed_at is not null as tel_verifie, a.metier as artisan,
      exists (select 1 from public.administrateurs where user_id = p.id) as admin,
      (select count(*)::int from public.demandes where client_id = p.id) as demandes,
      (select count(*)::int from public.parrainages where parrain_id = p.id and valide_le is not null) as filleuls,
      public.trophee_de(p.id) as trophee
    from public.profils p join auth.users u on u.id = p.id left join public.artisans a on a.user_id = p.id
    where p_exemples or not p.exemple order by p.cree_le desc limit 2000) x);
end $$;

create function public.admin_whatsapp(p_actif boolean) returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform public.exiger_admin();
  update public.reglages set whatsapp = p_actif where seul;
  perform public.noter_journal(case when p_actif then 'Vérification WhatsApp activée' else 'Vérification WhatsApp arrêtée' end, '');
end $$;

revoke all on function public.garder_numero_verifie(), public.admin_whatsapp(boolean) from public, anon, authenticated;
grant execute on function public.admin_whatsapp(boolean) to authenticated;
