-- Le téléphone n'est plus demandé à l'inscription, mais à la première demande ou à la création de la fiche d'artisan.
alter table public.profils alter column telephone drop not null;

create or replace function public.garder_numero_verifie() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_tel text;
begin
  select '+' || ltrim(phone, '+') into v_tel from auth.users where id = new.id and nullif(phone, '') is not null;
  if v_tel is not null then new.telephone := v_tel; end if;
  if tg_op = 'UPDATE' and new.telephone is distinct from old.telephone then new.numero_verifie := false; end if;
  return new;
end $$;
