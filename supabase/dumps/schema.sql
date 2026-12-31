--
-- PostgreSQL database dump
--


-- Dumped from database version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)
-- Dumped by pg_dump version 16.16 (Ubuntu 16.16-0ubuntu0.24.04.1)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA public;


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS 'standard public schema';


--
-- Name: admin_ajouter_admin(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_ajouter_admin(p_email text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_id uuid;
begin
  perform public.exiger_admin();
  select id into v_id from auth.users where lower(email) = lower(trim(p_email)) and email_confirmed_at is not null and email not like '%@exemple.invalid';
  if v_id is null then raise exception 'Aucun compte confirmé avec cet e-mail. La personne doit d''abord s''inscrire sur le site'; end if;
  insert into public.administrateurs values (v_id) on conflict do nothing;
  if not found then raise exception 'Cette personne est déjà administrateur'; end if;
  perform public.noter_journal('Administrateur ajouté', lower(trim(p_email)));
end $$;


--
-- Name: admin_artisans(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_artisans() RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select a.*, p.nom as nom_complet, p.telephone, p.bloque, u.email, coalesce(i.texte, '') as note_interne, s.score, s.chantiers_notes
    from public.artisans a join public.profils p on p.id = a.user_id join auth.users u on u.id = a.user_id
    left join public.notes_internes i on i.artisan_id = a.id left join public.artisans_publics s on s.id = a.id
    order by a.exemple, a.statut <> 'en_attente', a.cree_le desc limit 2000) x);
end $$;


--
-- Name: admin_avis(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_avis(p_exemples boolean DEFAULT false) RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select n.*, a.nom as artisan, c.nom as client, c.exemple
    from public.notes n join public.artisans a on a.id = n.artisan_id
    join public.demandes d on d.id = n.demande_id join public.profils c on c.id = d.client_id
    where p_exemples or not c.exemple order by n.cree_le desc limit 1000) x);
end $$;


--
-- Name: admin_bloquer(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_bloquer(p_compte uuid, p_bloque boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_nom text;
begin
  perform public.exiger_admin();
  if exists (select 1 from public.administrateurs where user_id = p_compte) then raise exception 'Un administrateur ne peut pas être bloqué'; end if;
  update public.profils set bloque = p_bloque where id = p_compte returning nom into v_nom;
  if v_nom is null then raise exception 'Compte introuvable'; end if;
  if p_bloque then update public.artisans set statut = 'refuse', motif = 'Compte bloqué' where user_id = p_compte; end if;
  perform public.noter_journal(case when p_bloque then 'Compte bloqué' else 'Compte débloqué' end, v_nom);
end $$;


--
-- Name: admin_code_numero(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_code_numero(p_compte uuid) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_code text; v_nom text;
begin
  perform public.exiger_admin();
  select nom into v_nom from public.profils where id = p_compte and not bloque;
  if v_nom is null then raise exception 'Compte introuvable ou bloqué'; end if;
  if public.numero_ok(p_compte) then raise exception 'Ce numéro est déjà vérifié'; end if;
  v_code := (('x' || substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 8))::bit(32)::bigint % 900000 + 100000)::text;
  insert into public.codes_numero values (p_compte, v_code, 0, now() + interval '24 hours')
    on conflict (compte) do update set code = excluded.code, essais = 0, expire_le = excluded.expire_le;
  perform public.noter_journal('Code WhatsApp créé', v_nom);
  return v_code;
end $$;


--
-- Name: admin_comptes(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_comptes(p_exemples boolean DEFAULT false) RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select p.id, p.nom, p.telephone, p.bloque, p.exemple, p.cree_le, u.email, public.compte_ok(p.id) as tel_verifie, a.metier as artisan,
      exists (select 1 from public.codes_numero c where c.compte = p.id and c.expire_le > now() and c.essais < 5) as code_envoye,
      exists (select 1 from public.administrateurs where user_id = p.id) as admin,
      (select count(*)::int from public.demandes where client_id = p.id) as demandes,
      (select count(*)::int from public.parrainages where parrain_id = p.id and valide_le is not null) as filleuls,
      public.trophee_de(p.id) as trophee
    from public.profils p join auth.users u on u.id = p.id left join public.artisans a on a.user_id = p.id
    where p_exemples or not p.exemple order by p.cree_le desc limit 2000) x);
end $$;


--
-- Name: admin_demandes(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_demandes(p_exemples boolean DEFAULT false) RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return (select coalesce(json_agg(x), '[]') from (
    select d.*, c.nom as client, c.telephone as client_tel, public.compte_ok(c.id) as client_verifie, a.nom as artisan, ap.telephone as artisan_tel, c.exemple,
      (select count(*)::int from public.reponses r where r.demande_id = d.id) as reponses
    from public.demandes d join public.profils c on c.id = d.client_id
    left join public.artisans a on a.id = d.artisan_id left join public.profils ap on ap.id = a.user_id
    where p_exemples or not c.exemple order by d.cree_le desc limit 1000) x);
end $$;


--
-- Name: admin_equipe(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_equipe() RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return json_build_object(
    'admins', (select coalesce(json_agg(x), '[]') from (select u.id, u.email, u.id = auth.uid() as moi
      from public.administrateurs a join auth.users u on u.id = a.user_id order by u.email) x),
    'journal', (select coalesce(json_agg(x), '[]') from (select j.action, j.cible, j.cree_le, coalesce(u.email, 'compte supprimé') as email
      from public.journal j left join auth.users u on u.id = j.admin_id order by j.id desc limit 200) x));
end $$;


--
-- Name: admin_essai(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_essai(p_actif boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  update public.reglages set essai = coalesce(p_actif, false) where seul;
  perform public.noter_journal(case when p_actif then 'Mode essai activé' else 'Mode essai arrêté' end, '');
end $$;


--
-- Name: admin_liberer_demande(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_liberer_demande(p_demande uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_artisan uuid; v_d public.demandes;
begin
  perform public.exiger_admin();
  select artisan_id into v_artisan from public.demandes where id = p_demande and etape = 'acceptee' for update;
  if v_artisan is null then raise exception 'Seule une demande avec un artisan choisi peut être rouverte'; end if;
  update public.demandes set etape = 'publiee', artisan_id = null where id = p_demande returning * into v_d;
  delete from public.reponses where demande_id = p_demande and artisan_id = v_artisan;
  perform public.noter_journal('Demande rouverte', v_d.metier || ', ' || v_d.ville);
end $$;


--
-- Name: admin_masquer_avis(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_masquer_avis(p_demande uuid, p_masque boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_nom text;
begin
  perform public.exiger_admin();
  update public.notes n set masque = p_masque from public.artisans a where n.demande_id = p_demande and a.id = n.artisan_id returning a.nom into v_nom;
  if v_nom is null then raise exception 'Avis introuvable'; end if;
  perform public.noter_journal(case when p_masque then 'Avis masqué' else 'Avis affiché' end, 'Artisan : ' || v_nom);
end $$;


--
-- Name: admin_modifier_artisan(uuid, text, text, text, text, text, integer, integer, text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text, p_experience integer, p_deplacement integer, p_presentation text, p_note text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  update public.artisans set nom = trim(p_nom), metier = p_metier, ville = p_ville, secteur = nullif(p_secteur, ''), quartier = nullif(p_quartier, ''),
    experience = p_experience, deplacement_dh = p_deplacement, presentation = trim(p_presentation) where id = p_artisan;
  if not found then raise exception 'Artisan introuvable'; end if;
  if trim(coalesce(p_note, '')) = '' then delete from public.notes_internes where artisan_id = p_artisan;
  else insert into public.notes_internes values (p_artisan, trim(p_note)) on conflict (artisan_id) do update set texte = excluded.texte; end if;
  perform public.noter_journal('Fiche modifiée', trim(p_nom));
end $$;


--
-- Name: admin_numero_whatsapp(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_numero_whatsapp(p_numero text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare v text := nullif(regexp_replace(coalesce(p_numero, ''), '[^0-9]', '', 'g'), '');
begin
  perform public.exiger_admin();
  if v !~ '^[1-9][0-9]{8,14}$' then raise exception 'Ce numéro est incorrect'; end if;
  update public.reglages set numero_whatsapp = v where seul;
  perform public.noter_journal(case when v is null then 'Vérification par message WhatsApp arrêtée' else 'Vérification par message WhatsApp activée' end, coalesce('+' || v, ''));
end $_$;


--
-- Name: admin_paliers(integer, integer, integer, integer); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_paliers(p_bronze integer, p_argent integer, p_or integer, p_diamant integer) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  if not coalesce(0 < p_bronze and p_bronze < p_argent and p_argent < p_or and p_or < p_diamant and p_diamant <= 10000, false) then
    raise exception 'Chaque trophée doit demander plus de filleuls que le précédent'; end if;
  update public.paliers set seuil = seuil + 1000000 where true;
  update public.paliers set seuil = case trophee when 'Bronze' then p_bronze when 'Argent' then p_argent when 'Or' then p_or else p_diamant end where true;
  perform public.noter_journal('Trophées modifiés', format('%s, %s, %s, %s filleuls', p_bronze, p_argent, p_or, p_diamant));
end $$;


--
-- Name: admin_resume(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_resume() RETURNS json
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  return json_build_object(
    'a_verifier', (select count(*) from public.artisans where statut = 'en_attente' and not exemple),
    'en_ligne', (select count(*) from public.artisans where statut = 'valide' and not exemple),
    'comptes', (select count(*) from public.profils where not exemple),
    'comptes_7j', (select count(*) from public.profils where not exemple and cree_le > now() - interval '7 days'),
    'demandes', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple),
    'demandes_7j', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.cree_le > now() - interval '7 days'),
    'sans_reponse', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'publiee'
      and not exists (select 1 from public.reponses r where r.demande_id = d.id)),
    'ouvertes', (select count(*) from public.demandes d join public.profils p on p.id = d.client_id where not p.exemple and d.etape = 'publiee'),
    'exemples', (select count(*) from public.artisans where exemple),
    'manques', (select coalesce(json_agg(x), '[]') from (
      select d.metier, d.ville, count(*)::int as nombre from public.demandes d join public.profils p on p.id = d.client_id
      where not p.exemple and d.etape = 'publiee' and not exists (select 1 from public.artisans a
        where a.metier = d.metier and a.ville = d.ville and a.statut = 'valide' and not a.exemple)
      group by d.metier, d.ville order by count(*) desc limit 10) x));
end $$;


--
-- Name: admin_retirer_admin(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_retirer_admin(p_compte uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  if p_compte = auth.uid() then raise exception 'Vous ne pouvez pas retirer votre propre accès'; end if;
  delete from public.administrateurs where user_id = p_compte;
  if not found then raise exception 'Administrateur introuvable'; end if;
  perform public.noter_journal('Administrateur retiré', (select email from auth.users where id = p_compte));
end $$;


--
-- Name: admin_supprimer_demande(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_supprimer_demande(p_demande uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_d public.demandes;
begin
  perform public.exiger_admin();
  delete from public.demandes where id = p_demande and etape <> 'notee' returning * into v_d;
  if v_d.id is null then raise exception 'Une demande notée ne se supprime pas : masquez plutôt son avis'; end if;
  perform public.noter_journal('Demande supprimée', v_d.metier || ', ' || v_d.ville);
end $$;


--
-- Name: admin_supprimer_exemples(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_supprimer_exemples() RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  delete from auth.users where email like '%@exemple.invalid';
  perform public.noter_journal('Exemples supprimés', '');
end $$;


--
-- Name: admin_whatsapp(boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_whatsapp(p_actif boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  perform public.exiger_admin();
  -- À l'arrêt, les numéros déjà vérifiés par Supabase le restent.
  if not p_actif then update public.profils set numero_verifie = true where not numero_verifie and public.numero_ok(id); end if;
  update public.reglages set whatsapp = p_actif, whatsapp_depuis = case when p_actif then now() end where seul;
  perform public.noter_journal(case when p_actif then 'Envoi automatique des codes activé' else 'Envoi automatique des codes arrêté' end, '');
end $$;


--
-- Name: ajouter_parrain(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.ajouter_parrain(p_code text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_parrain uuid;
begin
  select id into v_parrain from public.profils where code_parrainage = upper(trim(p_code)) and not exemple;
  if v_parrain is null or v_parrain = auth.uid()
    or not exists (select 1 from public.profils where id = auth.uid() and cree_le > now() - interval '7 days')
    or exists (select 1 from public.parrainages where filleul_id = v_parrain and parrain_id = auth.uid())
    or exists (select 1 from public.demandes where client_id = auth.uid() and etape = 'notee')
    or exists (select 1 from public.artisans where user_id = auth.uid() and statut = 'valide')
  then return false; end if;
  insert into public.parrainages (filleul_id, parrain_id) values (auth.uid(), v_parrain) on conflict do nothing;
  return found;
end $$;


--
-- Name: annuler_accord(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.annuler_accord(p_demande uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_artisan uuid;
begin
  select d.artisan_id into v_artisan from public.demandes d join public.artisans a on a.id = d.artisan_id
    where d.id = p_demande and d.etape = 'acceptee' and auth.uid() in (d.client_id, a.user_id) for update of d;
  if v_artisan is null then raise exception 'Cette demande ne peut plus être modifiée'; end if;
  update public.demandes set etape = 'publiee', artisan_id = null where id = p_demande;
  delete from public.reponses where demande_id = p_demande and artisan_id = v_artisan;
end $$;


--
-- Name: apercu_annuaire(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.apercu_annuaire() RETURNS TABLE(metier text, ville text, nombre integer, exemples integer)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select metier, ville, count(*)::int, (count(*) filter (where exemple))::int
  from public.artisans where statut = 'valide' group by metier, ville order by metier, ville;
$$;


--
-- Name: artisan_concerne(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.artisan_concerne(p_demande uuid) RETURNS uuid
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select a.id from public.demandes d
  join public.artisans a on a.metier = d.metier and a.ville = d.ville and a.user_id = auth.uid() and a.statut = 'valide'
  join public.profils c on c.id = d.client_id and not c.bloque
  where d.id = p_demande and d.etape = 'publiee' and d.client_id <> auth.uid() and public.compte_ok(c.id) and public.compte_verifie();
$$;


--
-- Name: choisir_reponse(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.choisir_reponse(p_demande uuid, p_artisan uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if not public.compte_verifie() then raise exception 'Vérifiez d''abord votre numéro WhatsApp'; end if;
  update public.demandes d set artisan_id = p_artisan, etape = 'acceptee'
    where d.id = p_demande and d.client_id = auth.uid() and d.etape = 'publiee'
      and exists (select 1 from public.reponses r join public.artisans a on a.id = r.artisan_id
        where r.demande_id = d.id and r.artisan_id = p_artisan and a.statut = 'valide');
  if not found then raise exception 'Cet artisan n''est plus disponible pour cette demande'; end if;
end $$;


--
-- Name: code_a_envoyer(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.code_a_envoyer() RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_code text;
begin
  if (select numero_whatsapp from public.reglages) is null or public.compte_ok(auth.uid())
    or not exists (select 1 from public.profils where id = auth.uid() and not bloque) then return null; end if;
  v_code := (('x' || substr(md5(gen_random_uuid()::text || gen_random_uuid()::text), 1, 8))::bit(32)::bigint % 900000 + 100000)::text;
  insert into public.codes_a_envoyer as c values (auth.uid(), v_code, now() + interval '24 hours')
    on conflict (compte) do update set code = case when c.expire_le > now() + interval '1 hour' then c.code else excluded.code end,
      expire_le = case when c.expire_le > now() + interval '1 hour' then c.expire_le else excluded.expire_le end
    returning code into v_code;
  return v_code;
end $$;


--
-- Name: compte_ok(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.compte_ok(p_compte uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select (exists (select 1 from public.profils where id = p_compte) and (select essai from public.reglages)) or public.numero_ok(p_compte)
    or exists (select 1 from auth.users u where u.id = p_compte and nullif(u.email, '') is not null and u.email_confirmed_at is not null
      and coalesce(u.raw_app_meta_data ->> 'essai', '') <> 'true');
$$;


--
-- Name: compte_verifie(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.compte_verifie() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select (public.est_admin() or public.compte_ok(auth.uid()))
    and not exists (select 1 from public.profils where id = auth.uid() and bloque);
$$;


--
-- Name: contact_demande(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.contact_demande(p_demande uuid) RETURNS TABLE(nom text, telephone text)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select p.nom, p.telephone
  from public.demandes d
  join public.artisans a on a.id = d.artisan_id
  join public.profils p on p.id = case when d.client_id = auth.uid() then a.user_id else d.client_id end
  where d.id = p_demande and auth.uid() in (d.client_id, a.user_id);
$$;


--
-- Name: demandes_pour_moi(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.demandes_pour_moi() RETURNS json
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select coalesce(json_agg(x order by x.cree_le desc), '[]') from (
    select d.id, d.metier, d.ville, d.secteur, d.quartier, d.description, d.delai, d.budget_dh, d.cree_le, public.nom_court(c.nom) as client,
      (select count(*)::int from public.reponses r where r.demande_id = d.id) as reponses, m.prix_dh as mon_prix, m.message as mon_message,
      case when d.artisan_id = a.id then 'choisi' when d.etape <> 'publiee' then 'perdue' when m.artisan_id is not null then 'repondu' else 'ouverte' end as etat, d.etape
    from public.artisans a
    join public.demandes d on d.metier = a.metier and d.ville = a.ville or d.artisan_id = a.id
      or exists (select 1 from public.reponses r where r.demande_id = d.id and r.artisan_id = a.id)
    join public.profils c on c.id = d.client_id
    left join public.reponses m on m.demande_id = d.id and m.artisan_id = a.id
    where a.user_id = auth.uid() and (d.artisan_id = a.id or m.artisan_id is not null or public.artisan_concerne(d.id) is not null)
    order by d.cree_le desc limit 100) x;
$$;


--
-- Name: essai_ouvert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.essai_ouvert() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select (select essai from public.reglages) and (select count(*) < 30 from auth.users where created_at > now() - interval '1 hour');
$$;


--
-- Name: est_admin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.est_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select exists (select 1 from public.administrateurs where user_id = auth.uid());
$$;


--
-- Name: exiger_admin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.exiger_admin() RETURNS void
    LANGUAGE plpgsql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if not public.est_admin() then raise exception 'Réservé aux administrateurs'; end if;
end $$;


--
-- Name: garder_numero_verifie(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.garder_numero_verifie() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_tel text;
begin
  select '+' || ltrim(phone, '+') into v_tel from auth.users where id = new.id and nullif(phone, '') is not null;
  if v_tel is not null then new.telephone := v_tel; end if;
  if tg_op = 'UPDATE' and new.telephone is distinct from old.telephone then new.numero_verifie := false; end if;
  return new;
end $$;


--
-- Name: message_whatsapp_recu(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.message_whatsapp_recu(p_numero text, p_texte text) RETURNS boolean
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $_$
declare v_comptes uuid[];
begin
  with x as (delete from public.codes_a_envoyer c using public.profils p
    where p.id = c.compte and not p.bloque and c.expire_le > now()
      and ltrim(p.telephone, '+') = p_numero and p_texte ~ ('(^|[^0-9])' || c.code || '([^0-9]|$)')
    returning c.compte) select array_agg(compte) into v_comptes from x;
  if v_comptes is null then return false; end if;
  update public.profils set numero_verifie = true where id = any (v_comptes);
  delete from public.codes_numero where compte = any (v_comptes);
  return true;
end $_$;


--
-- Name: mon_parrainage(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.mon_parrainage() RETURNS TABLE(code text, inscrits integer, valides integer, trophee text, prochain text, seuil integer, visible boolean, peut_ajouter_parrain boolean)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  with n as (select count(*)::int as inscrits, count(valide_le)::int as valides
    from public.parrainages where parrain_id = auth.uid())
  select p.code_parrainage, n.inscrits, n.valides, public.trophee_de(p.id), s.trophee, s.seuil, p.classement_visible,
    p.cree_le > now() - interval '7 days' and not exists (select 1 from public.parrainages where filleul_id = p.id)
  from public.profils p cross join n
  left join lateral (select trophee, seuil from public.paliers where seuil > n.valides order by rang limit 1) s on true
  where p.id = auth.uid();
$$;


--
-- Name: nom_court(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.nom_court(p_nom text) RETURNS text
    LANGUAGE sql IMMUTABLE
    SET search_path TO ''
    AS $$
  select case when position(' ' in trim(p_nom)) = 0 then trim(p_nom)
    else split_part(trim(p_nom), ' ', 1) || ' ' || upper(left(regexp_replace(trim(p_nom), '^.*\s', ''), 1)) || '.' end;
$$;


--
-- Name: noter_artisan(uuid, integer, integer, integer, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.noter_artisan(p_demande uuid, p_qualite integer, p_ponctualite integer, p_prix integer, p_proprete integer, p_commentaire text DEFAULT ''::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_artisan uuid;
begin
  update public.demandes set etape = 'notee'
    where id = p_demande and client_id = auth.uid() and etape = 'terminee' and artisan_id is not null
    returning artisan_id into v_artisan;
  if v_artisan is null then raise exception 'Seul un chantier terminé peut être noté, une seule fois'; end if;
  insert into public.notes (demande_id, artisan_id, qualite, ponctualite, prix_respecte, proprete, commentaire)
    values (p_demande, v_artisan, p_qualite, p_ponctualite, p_prix, p_proprete, coalesce(p_commentaire, ''));
end $$;


--
-- Name: noter_journal(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.noter_journal(p_action text, p_cible text) RETURNS void
    LANGUAGE sql SECURITY DEFINER
    SET search_path TO ''
    AS $$
  insert into public.journal (admin_id, action, cible) values (auth.uid(), p_action, coalesce(p_cible, ''));
$$;


--
-- Name: numero_ok(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.numero_ok(p_compte uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select exists (select 1 from public.profils where id = p_compte and numero_verifie)
    or exists (select 1 from public.administrateurs where user_id = p_compte)
    or exists (select 1 from auth.users u, public.reglages r where u.id = p_compte and r.whatsapp and u.phone_confirmed_at >= r.whatsapp_depuis);
$$;


--
-- Name: refuser_compte_bloque(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.refuser_compte_bloque() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if exists (select 1 from public.profils where id = auth.uid() and bloque) then
    raise exception 'Votre compte est bloqué. Contactez Anam3ak';
  end if;
  if tg_table_name = 'demandes' then
    if tg_op = 'INSERT' and auth.uid() is not null
      and (select count(*) from public.demandes where client_id = auth.uid() and etape = 'publiee') >= 10 then
      raise exception 'Vous avez déjà 10 demandes ouvertes. Supprimez-en une avant d''en publier une autre';
    end if;
  elsif auth.uid() is not null and not public.compte_verifie() then
    raise exception 'Vérifiez d''abord votre numéro WhatsApp';
  end if;
  return new;
end $$;


--
-- Name: repondre(uuid, integer, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.repondre(p_demande uuid, p_prix integer, p_message text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_artisan uuid;
begin
  perform 1 from public.demandes where id = p_demande for share;
  v_artisan := public.artisan_concerne(p_demande);
  if v_artisan is null then raise exception 'Cette demande n''est plus ouverte'; end if;
  insert into public.reponses (demande_id, artisan_id, prix_dh, message) values (p_demande, v_artisan, p_prix, trim(p_message))
    on conflict (demande_id, artisan_id) do update set prix_dh = excluded.prix_dh, message = excluded.message;
end $$;


--
-- Name: retirer_reponse(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.retirer_reponse(p_demande uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  delete from public.reponses r using public.artisans a, public.demandes d
    where r.demande_id = p_demande and a.id = r.artisan_id and a.user_id = auth.uid() and d.id = r.demande_id and d.etape = 'publiee';
  if not found then raise exception 'Cette réponse ne peut plus être retirée'; end if;
end $$;


--
-- Name: revoir_artisan_modifie(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.revoir_artisan_modifie() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
begin
  if public.est_admin() and old.user_id is distinct from auth.uid() then return new; end if;
  if new.metier <> old.metier then
    new.metier_verifie := false;
    new.references_verifiees := false;
    new.statut := 'en_attente';
  end if;
  if new.nom <> old.nom then
    new.identite_verifiee := false;
    new.statut := 'en_attente';
  end if;
  return new;
end $$;


--
-- Name: terminer_demande(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.terminer_demande(p_demande uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  update public.demandes set etape = 'terminee', terminee_le = now()
    where id = p_demande and client_id = auth.uid() and etape = 'acceptee' and artisan_id is not null;
  if not found then raise exception 'Choisissez d''abord un artisan'; end if;
end $$;


--
-- Name: trophee_de(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.trophee_de(p_user uuid) RETURNS text
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select trophee from public.paliers
  where seuil <= (select count(*) from public.parrainages where parrain_id = p_user and valide_le is not null)
  order by rang desc limit 1;
$$;


--
-- Name: valider_parrainage_artisan(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.valider_parrainage_artisan() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if new.statut = 'valide' and old.statut <> 'valide' then
    update public.parrainages set valide_le = now() where filleul_id = new.user_id and valide_le is null;
  end if;
  return null;
end $$;


--
-- Name: valider_parrainage_client(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.valider_parrainage_client() RETURNS trigger
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  update public.parrainages p set valide_le = now()
  from public.demandes d, public.artisans a
  where d.id = new.demande_id and a.id = new.artisan_id and not a.exemple
    and p.filleul_id = d.client_id and p.valide_le is null and a.user_id <> p.parrain_id;
  return null;
end $$;


--
-- Name: verifier_artisan(uuid, text, boolean, boolean, boolean, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text DEFAULT ''::text) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_nom text;
begin
  perform public.exiger_admin();
  if p_statut = 'valide' and exists (select 1 from public.artisans a join public.profils p on p.id = a.user_id where a.id = p_artisan and p.bloque) then
    raise exception 'Débloquez d''abord ce compte'; end if;
  update public.artisans set statut = p_statut, identite_verifiee = p_identite, metier_verifie = p_metier, references_verifiees = p_references,
    motif = case when p_statut = 'refuse' then trim(coalesce(p_motif, '')) else '' end where id = p_artisan returning nom into v_nom;
  if v_nom is null then raise exception 'Artisan introuvable'; end if;
  perform public.noter_journal(case p_statut when 'valide' then 'Artisan mis en ligne' when 'refuse' then 'Artisan retiré ou refusé' else 'Artisan remis en vérification' end, v_nom);
end $$;


--
-- Name: verifier_numero(text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.verifier_numero(p_code text) RETURNS text
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v public.codes_numero;
begin
  update public.codes_numero set essais = essais + 1 where compte = auth.uid() returning * into v;
  if v.compte is null or v.expire_le < now() or v.essais > 5 then return 'expire'; end if;
  if v.code is distinct from trim(p_code) then return 'faux'; end if;
  update public.profils set numero_verifie = true where id = auth.uid();
  delete from public.codes_numero where compte = auth.uid();
  return 'ok';
end $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: administrateurs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.administrateurs (
    user_id uuid NOT NULL
);


--
-- Name: artisans; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.artisans (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    user_id uuid DEFAULT auth.uid() NOT NULL,
    nom text NOT NULL,
    metier text NOT NULL,
    ville text NOT NULL,
    secteur text,
    quartier text,
    experience smallint DEFAULT 0 NOT NULL,
    deplacement_dh integer DEFAULT 0 NOT NULL,
    presentation text DEFAULT ''::text NOT NULL,
    statut text DEFAULT 'en_attente'::text NOT NULL,
    identite_verifiee boolean DEFAULT false NOT NULL,
    metier_verifie boolean DEFAULT false NOT NULL,
    references_verifiees boolean DEFAULT false NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    exemple boolean DEFAULT false NOT NULL,
    motif text DEFAULT ''::text NOT NULL,
    CONSTRAINT artisans_deplacement_dh_check CHECK (((deplacement_dh >= 0) AND (deplacement_dh <= 5000))),
    CONSTRAINT artisans_experience_check CHECK (((experience >= 0) AND (experience <= 60))),
    CONSTRAINT artisans_metier_check CHECK ((metier = ANY (ARRAY['Plombier'::text, 'Électricien'::text, 'Peintre'::text, 'Menuisier'::text, 'Maçon'::text, 'Carreleur'::text, 'Climatisation'::text, 'Serrurier'::text]))),
    CONSTRAINT artisans_motif_check CHECK ((char_length(motif) <= 300)),
    CONSTRAINT artisans_nom_check CHECK (((char_length(nom) >= 2) AND (char_length(nom) <= 40))),
    CONSTRAINT artisans_presentation_check CHECK ((char_length(presentation) <= 300)),
    CONSTRAINT artisans_statut_check CHECK ((statut = ANY (ARRAY['en_attente'::text, 'valide'::text, 'refuse'::text]))),
    CONSTRAINT artisans_ville_check CHECK ((ville = ANY (ARRAY['Agadir'::text, 'Casablanca'::text, 'Fès'::text, 'Marrakech'::text, 'Meknès'::text, 'Oujda'::text, 'Rabat'::text, 'Tanger'::text, 'Témara'::text])))
);


--
-- Name: notes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notes (
    demande_id uuid NOT NULL,
    artisan_id uuid NOT NULL,
    qualite smallint NOT NULL,
    ponctualite smallint NOT NULL,
    prix_respecte smallint NOT NULL,
    proprete smallint NOT NULL,
    commentaire text DEFAULT ''::text NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    masque boolean DEFAULT false NOT NULL,
    CONSTRAINT notes_commentaire_check CHECK ((char_length(commentaire) <= 500)),
    CONSTRAINT notes_ponctualite_check CHECK (((ponctualite >= 1) AND (ponctualite <= 5))),
    CONSTRAINT notes_prix_respecte_check CHECK (((prix_respecte >= 1) AND (prix_respecte <= 5))),
    CONSTRAINT notes_proprete_check CHECK (((proprete >= 1) AND (proprete <= 5))),
    CONSTRAINT notes_qualite_check CHECK (((qualite >= 1) AND (qualite <= 5)))
);


--
-- Name: artisans_publics; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.artisans_publics AS
 SELECT a.id,
    a.nom,
    a.metier,
    a.ville,
    a.secteur,
    a.quartier,
    a.experience,
    a.deplacement_dh,
    a.presentation,
    a.identite_verifiee,
    a.metier_verifie,
    a.references_verifiees,
    n.nombre AS chantiers_notes,
    n.qualite,
    n.ponctualite,
    n.prix_respecte,
    n.proprete,
    (round((((((15 * (a.identite_verifiee)::integer) + (15 * (a.metier_verifie)::integer)) + (10 * (a.references_verifiees)::integer)))::numeric + ((((60)::numeric * COALESCE(((((n.qualite + n.ponctualite) + n.prix_respecte) + n.proprete) / (4)::numeric), (0)::numeric)) / (5)::numeric) * LEAST((1)::numeric, ((n.nombre)::numeric / 10.0))))))::integer AS score,
    a.exemple,
    public.trophee_de(a.user_id) AS trophee
   FROM (public.artisans a
     CROSS JOIN LATERAL ( SELECT count(*) AS nombre,
            avg(notes.qualite) AS qualite,
            avg(notes.ponctualite) AS ponctualite,
            avg(notes.prix_respecte) AS prix_respecte,
            avg(notes.proprete) AS proprete
           FROM public.notes
          WHERE ((notes.artisan_id = a.id) AND (NOT notes.masque))) n)
  WHERE ((a.statut = 'valide'::text) AND ( SELECT public.compte_verifie() AS compte_verifie));


--
-- Name: avis_publics; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.avis_publics AS
 SELECT n.artisan_id,
    n.qualite,
    n.ponctualite,
    n.prix_respecte,
    n.proprete,
    n.commentaire,
    (n.cree_le)::date AS date
   FROM (public.notes n
     JOIN public.artisans a ON ((a.id = n.artisan_id)))
  WHERE ((a.statut = 'valide'::text) AND (NOT n.masque) AND ( SELECT public.compte_verifie() AS compte_verifie));


--
-- Name: classement_parrains; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.classement_parrains AS
SELECT
    NULL::text AS nom,
    NULL::integer AS valides,
    NULL::text AS trophee,
    NULL::boolean AS exemple;


--
-- Name: codes_a_envoyer; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.codes_a_envoyer (
    compte uuid NOT NULL,
    code text NOT NULL,
    expire_le timestamp with time zone NOT NULL
);


--
-- Name: codes_numero; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.codes_numero (
    compte uuid NOT NULL,
    code text NOT NULL,
    essais integer DEFAULT 0 NOT NULL,
    expire_le timestamp with time zone NOT NULL
);


--
-- Name: demandes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.demandes (
    id uuid DEFAULT gen_random_uuid() NOT NULL,
    client_id uuid DEFAULT auth.uid() NOT NULL,
    artisan_id uuid,
    metier text NOT NULL,
    ville text NOT NULL,
    secteur text,
    quartier text,
    description text NOT NULL,
    delai text DEFAULT 'Date à convenir'::text NOT NULL,
    etape text DEFAULT 'publiee'::text NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    terminee_le timestamp with time zone,
    budget_dh integer,
    CONSTRAINT demandes_budget_dh_check CHECK (((budget_dh >= 1) AND (budget_dh <= 10000000))),
    CONSTRAINT demandes_delai_check CHECK ((char_length(delai) <= 40)),
    CONSTRAINT demandes_description_check CHECK (((char_length(description) >= 3) AND (char_length(description) <= 500))),
    CONSTRAINT demandes_etape_check CHECK ((etape = ANY (ARRAY['publiee'::text, 'acceptee'::text, 'terminee'::text, 'notee'::text]))),
    CONSTRAINT demandes_metier_check CHECK ((metier = ANY (ARRAY['Plombier'::text, 'Électricien'::text, 'Peintre'::text, 'Menuisier'::text, 'Maçon'::text, 'Carreleur'::text, 'Climatisation'::text, 'Serrurier'::text]))),
    CONSTRAINT demandes_ville_check CHECK ((ville = ANY (ARRAY['Agadir'::text, 'Casablanca'::text, 'Fès'::text, 'Marrakech'::text, 'Meknès'::text, 'Oujda'::text, 'Rabat'::text, 'Tanger'::text, 'Témara'::text])))
);


--
-- Name: journal; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.journal (
    id bigint NOT NULL,
    admin_id uuid,
    action text NOT NULL,
    cible text DEFAULT ''::text NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: journal_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.journal ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.journal_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: notes_internes; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notes_internes (
    artisan_id uuid NOT NULL,
    texte text NOT NULL,
    CONSTRAINT notes_internes_texte_check CHECK ((char_length(texte) <= 1000))
);


--
-- Name: paliers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.paliers (
    trophee text NOT NULL,
    rang smallint NOT NULL,
    seuil integer NOT NULL,
    CONSTRAINT paliers_seuil_check CHECK ((seuil > 0))
);


--
-- Name: parrainages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parrainages (
    filleul_id uuid NOT NULL,
    parrain_id uuid NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    valide_le timestamp with time zone,
    CONSTRAINT parrainages_check CHECK ((filleul_id <> parrain_id))
);


--
-- Name: profils; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.profils (
    id uuid NOT NULL,
    nom text NOT NULL,
    telephone text,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    exemple boolean DEFAULT false NOT NULL,
    code_parrainage text DEFAULT upper(substr(md5((gen_random_uuid())::text), 1, 7)) NOT NULL,
    classement_visible boolean DEFAULT false NOT NULL,
    bloque boolean DEFAULT false NOT NULL,
    numero_verifie boolean DEFAULT false NOT NULL,
    CONSTRAINT profils_nom_check CHECK (((char_length(nom) >= 2) AND (char_length(nom) <= 60))),
    CONSTRAINT profils_telephone_check CHECK ((telephone ~ '^\+?[0-9]{9,15}$'::text))
);


--
-- Name: reglages; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reglages (
    seul boolean DEFAULT true NOT NULL,
    whatsapp boolean DEFAULT false NOT NULL,
    whatsapp_depuis timestamp with time zone,
    numero_whatsapp text,
    essai boolean DEFAULT false NOT NULL,
    CONSTRAINT reglages_numero_whatsapp_check CHECK ((numero_whatsapp ~ '^[1-9][0-9]{8,14}$'::text)),
    CONSTRAINT reglages_seul_check CHECK (seul)
);


--
-- Name: reponses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.reponses (
    demande_id uuid NOT NULL,
    artisan_id uuid NOT NULL,
    prix_dh integer,
    message text NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT reponses_message_check CHECK (((char_length(message) >= 3) AND (char_length(message) <= 500))),
    CONSTRAINT reponses_prix_dh_check CHECK (((prix_dh >= 1) AND (prix_dh <= 10000000)))
);


--
-- Name: administrateurs administrateurs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.administrateurs
    ADD CONSTRAINT administrateurs_pkey PRIMARY KEY (user_id);


--
-- Name: artisans artisans_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.artisans
    ADD CONSTRAINT artisans_pkey PRIMARY KEY (id);


--
-- Name: artisans artisans_user_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.artisans
    ADD CONSTRAINT artisans_user_id_key UNIQUE (user_id);


--
-- Name: codes_a_envoyer codes_a_envoyer_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codes_a_envoyer
    ADD CONSTRAINT codes_a_envoyer_pkey PRIMARY KEY (compte);


--
-- Name: codes_numero codes_numero_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codes_numero
    ADD CONSTRAINT codes_numero_pkey PRIMARY KEY (compte);


--
-- Name: demandes demandes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.demandes
    ADD CONSTRAINT demandes_pkey PRIMARY KEY (id);


--
-- Name: journal journal_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.journal
    ADD CONSTRAINT journal_pkey PRIMARY KEY (id);


--
-- Name: notes_internes notes_internes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes_internes
    ADD CONSTRAINT notes_internes_pkey PRIMARY KEY (artisan_id);


--
-- Name: notes notes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes
    ADD CONSTRAINT notes_pkey PRIMARY KEY (demande_id);


--
-- Name: paliers paliers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paliers
    ADD CONSTRAINT paliers_pkey PRIMARY KEY (trophee);


--
-- Name: paliers paliers_rang_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paliers
    ADD CONSTRAINT paliers_rang_key UNIQUE (rang);


--
-- Name: paliers paliers_seuil_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.paliers
    ADD CONSTRAINT paliers_seuil_key UNIQUE (seuil);


--
-- Name: parrainages parrainages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parrainages
    ADD CONSTRAINT parrainages_pkey PRIMARY KEY (filleul_id);


--
-- Name: profils profils_code_parrainage_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profils
    ADD CONSTRAINT profils_code_parrainage_key UNIQUE (code_parrainage);


--
-- Name: profils profils_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profils
    ADD CONSTRAINT profils_pkey PRIMARY KEY (id);


--
-- Name: reglages reglages_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reglages
    ADD CONSTRAINT reglages_pkey PRIMARY KEY (seul);


--
-- Name: reponses reponses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reponses
    ADD CONSTRAINT reponses_pkey PRIMARY KEY (demande_id, artisan_id);


--
-- Name: artisans_recherche; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX artisans_recherche ON public.artisans USING btree (ville, metier) WHERE (statut = 'valide'::text);


--
-- Name: demandes_artisan; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX demandes_artisan ON public.demandes USING btree (artisan_id);


--
-- Name: demandes_client; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX demandes_client ON public.demandes USING btree (client_id);


--
-- Name: demandes_ouvertes; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX demandes_ouvertes ON public.demandes USING btree (ville, metier) WHERE (etape = 'publiee'::text);


--
-- Name: notes_artisan; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notes_artisan ON public.notes USING btree (artisan_id);


--
-- Name: parrainages_parrain; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parrainages_parrain ON public.parrainages USING btree (parrain_id) WHERE (valide_le IS NOT NULL);


--
-- Name: reponses_artisan; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX reponses_artisan ON public.reponses USING btree (artisan_id);


--
-- Name: classement_parrains _RETURN; Type: RULE; Schema: public; Owner: -
--

CREATE OR REPLACE VIEW public.classement_parrains AS
 SELECT public.nom_court(p.nom) AS nom,
    (count(*))::integer AS valides,
    public.trophee_de(p.id) AS trophee,
    p.exemple
   FROM (public.profils p
     JOIN public.parrainages r ON (((r.parrain_id = p.id) AND (r.valide_le IS NOT NULL))))
  WHERE p.classement_visible
  GROUP BY p.id
  ORDER BY p.exemple, (count(*)) DESC, (min(r.valide_le))
 LIMIT 20;


--
-- Name: artisans artisans_bloque; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER artisans_bloque BEFORE INSERT OR UPDATE ON public.artisans FOR EACH ROW EXECUTE FUNCTION public.refuser_compte_bloque();


--
-- Name: artisans artisans_modifies; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER artisans_modifies BEFORE UPDATE OF nom, metier ON public.artisans FOR EACH ROW EXECUTE FUNCTION public.revoir_artisan_modifie();


--
-- Name: artisans artisans_parrainage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER artisans_parrainage AFTER UPDATE OF statut ON public.artisans FOR EACH ROW EXECUTE FUNCTION public.valider_parrainage_artisan();


--
-- Name: demandes demandes_bloque; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER demandes_bloque BEFORE INSERT OR UPDATE ON public.demandes FOR EACH ROW EXECUTE FUNCTION public.refuser_compte_bloque();


--
-- Name: notes notes_bloque; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notes_bloque BEFORE INSERT ON public.notes FOR EACH ROW EXECUTE FUNCTION public.refuser_compte_bloque();


--
-- Name: notes notes_parrainage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notes_parrainage AFTER INSERT ON public.notes FOR EACH ROW EXECUTE FUNCTION public.valider_parrainage_client();


--
-- Name: profils profils_numero; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER profils_numero BEFORE INSERT OR UPDATE OF telephone ON public.profils FOR EACH ROW EXECUTE FUNCTION public.garder_numero_verifie();


--
-- Name: administrateurs administrateurs_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.administrateurs
    ADD CONSTRAINT administrateurs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: artisans artisans_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.artisans
    ADD CONSTRAINT artisans_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: codes_a_envoyer codes_a_envoyer_compte_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codes_a_envoyer
    ADD CONSTRAINT codes_a_envoyer_compte_fkey FOREIGN KEY (compte) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: codes_numero codes_numero_compte_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.codes_numero
    ADD CONSTRAINT codes_numero_compte_fkey FOREIGN KEY (compte) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: demandes demandes_artisan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.demandes
    ADD CONSTRAINT demandes_artisan_id_fkey FOREIGN KEY (artisan_id) REFERENCES public.artisans(id) ON DELETE SET NULL;


--
-- Name: demandes demandes_client_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.demandes
    ADD CONSTRAINT demandes_client_id_fkey FOREIGN KEY (client_id) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: journal journal_admin_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.journal
    ADD CONSTRAINT journal_admin_id_fkey FOREIGN KEY (admin_id) REFERENCES auth.users(id) ON DELETE SET NULL;


--
-- Name: notes notes_artisan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes
    ADD CONSTRAINT notes_artisan_id_fkey FOREIGN KEY (artisan_id) REFERENCES public.artisans(id) ON DELETE CASCADE;


--
-- Name: notes notes_demande_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes
    ADD CONSTRAINT notes_demande_id_fkey FOREIGN KEY (demande_id) REFERENCES public.demandes(id) ON DELETE CASCADE;


--
-- Name: notes_internes notes_internes_artisan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notes_internes
    ADD CONSTRAINT notes_internes_artisan_id_fkey FOREIGN KEY (artisan_id) REFERENCES public.artisans(id) ON DELETE CASCADE;


--
-- Name: parrainages parrainages_filleul_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parrainages
    ADD CONSTRAINT parrainages_filleul_id_fkey FOREIGN KEY (filleul_id) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: parrainages parrainages_parrain_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parrainages
    ADD CONSTRAINT parrainages_parrain_id_fkey FOREIGN KEY (parrain_id) REFERENCES public.profils(id) ON DELETE CASCADE;


--
-- Name: profils profils_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.profils
    ADD CONSTRAINT profils_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;


--
-- Name: reponses reponses_artisan_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reponses
    ADD CONSTRAINT reponses_artisan_id_fkey FOREIGN KEY (artisan_id) REFERENCES public.artisans(id) ON DELETE CASCADE;


--
-- Name: reponses reponses_demande_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.reponses
    ADD CONSTRAINT reponses_demande_id_fkey FOREIGN KEY (demande_id) REFERENCES public.demandes(id) ON DELETE CASCADE;


--
-- Name: administrateurs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.administrateurs ENABLE ROW LEVEL SECURITY;

--
-- Name: artisans; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.artisans ENABLE ROW LEVEL SECURITY;

--
-- Name: codes_a_envoyer; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.codes_a_envoyer ENABLE ROW LEVEL SECURITY;

--
-- Name: codes_numero; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.codes_numero ENABLE ROW LEVEL SECURITY;

--
-- Name: artisans créer sa fiche artisan; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "créer sa fiche artisan" ON public.artisans FOR INSERT TO authenticated WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));


--
-- Name: profils créer son profil; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "créer son profil" ON public.profils FOR INSERT TO authenticated WITH CHECK ((id = ( SELECT auth.uid() AS uid)));


--
-- Name: demandes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.demandes ENABLE ROW LEVEL SECURITY;

--
-- Name: journal; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.journal ENABLE ROW LEVEL SECURITY;

--
-- Name: paliers lire les paliers; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire les paliers" ON public.paliers FOR SELECT TO anon, authenticated USING (true);


--
-- Name: reglages lire les réglages; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire les réglages" ON public.reglages FOR SELECT TO anon, authenticated USING (true);


--
-- Name: reponses lire les réponses à mes demandes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire les réponses à mes demandes" ON public.reponses FOR SELECT TO authenticated USING ((EXISTS ( SELECT 1
   FROM public.demandes d
  WHERE ((d.id = reponses.demande_id) AND (d.client_id = ( SELECT auth.uid() AS uid))))));


--
-- Name: demandes lire mes demandes; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire mes demandes" ON public.demandes FOR SELECT TO authenticated USING ((client_id = ( SELECT auth.uid() AS uid)));


--
-- Name: artisans lire sa fiche artisan; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire sa fiche artisan" ON public.artisans FOR SELECT TO authenticated USING (((user_id = ( SELECT auth.uid() AS uid)) OR ( SELECT public.est_admin() AS est_admin)));


--
-- Name: profils lire son profil; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire son profil" ON public.profils FOR SELECT TO authenticated USING (((id = ( SELECT auth.uid() AS uid)) OR ( SELECT public.est_admin() AS est_admin)));


--
-- Name: artisans modifier sa fiche artisan; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "modifier sa fiche artisan" ON public.artisans FOR UPDATE TO authenticated USING ((user_id = ( SELECT auth.uid() AS uid))) WITH CHECK ((user_id = ( SELECT auth.uid() AS uid)));


--
-- Name: profils modifier son profil; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "modifier son profil" ON public.profils FOR UPDATE TO authenticated USING ((id = ( SELECT auth.uid() AS uid))) WITH CHECK ((id = ( SELECT auth.uid() AS uid)));


--
-- Name: notes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notes ENABLE ROW LEVEL SECURITY;

--
-- Name: notes_internes; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.notes_internes ENABLE ROW LEVEL SECURITY;

--
-- Name: paliers; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.paliers ENABLE ROW LEVEL SECURITY;

--
-- Name: parrainages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.parrainages ENABLE ROW LEVEL SECURITY;

--
-- Name: profils; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.profils ENABLE ROW LEVEL SECURITY;

--
-- Name: demandes publier une demande; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "publier une demande" ON public.demandes FOR INSERT TO authenticated WITH CHECK ((client_id = ( SELECT auth.uid() AS uid)));


--
-- Name: reglages; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.reglages ENABLE ROW LEVEL SECURITY;

--
-- Name: reponses; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.reponses ENABLE ROW LEVEL SECURITY;

--
-- Name: demandes supprimer une demande non attribuée; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "supprimer une demande non attribuée" ON public.demandes FOR DELETE TO authenticated USING (((client_id = ( SELECT auth.uid() AS uid)) AND (etape = 'publiee'::text)));


--
-- Name: SCHEMA public; Type: ACL; Schema: -; Owner: -
--

GRANT USAGE ON SCHEMA public TO anon;
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT USAGE ON SCHEMA public TO service_role;


--
-- Name: FUNCTION admin_ajouter_admin(p_email text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_ajouter_admin(p_email text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_ajouter_admin(p_email text) TO service_role;
GRANT ALL ON FUNCTION public.admin_ajouter_admin(p_email text) TO authenticated;


--
-- Name: FUNCTION admin_artisans(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_artisans() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_artisans() TO service_role;
GRANT ALL ON FUNCTION public.admin_artisans() TO authenticated;


--
-- Name: FUNCTION admin_avis(p_exemples boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_avis(p_exemples boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_avis(p_exemples boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_avis(p_exemples boolean) TO authenticated;


--
-- Name: FUNCTION admin_bloquer(p_compte uuid, p_bloque boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_bloquer(p_compte uuid, p_bloque boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_bloquer(p_compte uuid, p_bloque boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_bloquer(p_compte uuid, p_bloque boolean) TO authenticated;


--
-- Name: FUNCTION admin_code_numero(p_compte uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_code_numero(p_compte uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_code_numero(p_compte uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_code_numero(p_compte uuid) TO authenticated;


--
-- Name: FUNCTION admin_comptes(p_exemples boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_comptes(p_exemples boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_comptes(p_exemples boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_comptes(p_exemples boolean) TO authenticated;


--
-- Name: FUNCTION admin_demandes(p_exemples boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_demandes(p_exemples boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_demandes(p_exemples boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_demandes(p_exemples boolean) TO authenticated;


--
-- Name: FUNCTION admin_equipe(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_equipe() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_equipe() TO service_role;
GRANT ALL ON FUNCTION public.admin_equipe() TO authenticated;


--
-- Name: FUNCTION admin_essai(p_actif boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_essai(p_actif boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_essai(p_actif boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_essai(p_actif boolean) TO authenticated;


--
-- Name: FUNCTION admin_liberer_demande(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_liberer_demande(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_liberer_demande(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_liberer_demande(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION admin_masquer_avis(p_demande uuid, p_masque boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_masquer_avis(p_demande uuid, p_masque boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_masquer_avis(p_demande uuid, p_masque boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_masquer_avis(p_demande uuid, p_masque boolean) TO authenticated;


--
-- Name: FUNCTION admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text, p_experience integer, p_deplacement integer, p_presentation text, p_note text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text, p_experience integer, p_deplacement integer, p_presentation text, p_note text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text, p_experience integer, p_deplacement integer, p_presentation text, p_note text) TO service_role;
GRANT ALL ON FUNCTION public.admin_modifier_artisan(p_artisan uuid, p_nom text, p_metier text, p_ville text, p_secteur text, p_quartier text, p_experience integer, p_deplacement integer, p_presentation text, p_note text) TO authenticated;


--
-- Name: FUNCTION admin_numero_whatsapp(p_numero text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_numero_whatsapp(p_numero text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_numero_whatsapp(p_numero text) TO service_role;
GRANT ALL ON FUNCTION public.admin_numero_whatsapp(p_numero text) TO authenticated;


--
-- Name: FUNCTION admin_paliers(p_bronze integer, p_argent integer, p_or integer, p_diamant integer); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_paliers(p_bronze integer, p_argent integer, p_or integer, p_diamant integer) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_paliers(p_bronze integer, p_argent integer, p_or integer, p_diamant integer) TO service_role;
GRANT ALL ON FUNCTION public.admin_paliers(p_bronze integer, p_argent integer, p_or integer, p_diamant integer) TO authenticated;


--
-- Name: FUNCTION admin_resume(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_resume() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_resume() TO service_role;
GRANT ALL ON FUNCTION public.admin_resume() TO authenticated;


--
-- Name: FUNCTION admin_retirer_admin(p_compte uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_retirer_admin(p_compte uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_retirer_admin(p_compte uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_retirer_admin(p_compte uuid) TO authenticated;


--
-- Name: FUNCTION admin_supprimer_demande(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_supprimer_demande(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_supprimer_demande(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.admin_supprimer_demande(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION admin_supprimer_exemples(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_supprimer_exemples() FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_supprimer_exemples() TO service_role;
GRANT ALL ON FUNCTION public.admin_supprimer_exemples() TO authenticated;


--
-- Name: FUNCTION admin_whatsapp(p_actif boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.admin_whatsapp(p_actif boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.admin_whatsapp(p_actif boolean) TO service_role;
GRANT ALL ON FUNCTION public.admin_whatsapp(p_actif boolean) TO authenticated;


--
-- Name: FUNCTION ajouter_parrain(p_code text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ajouter_parrain(p_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ajouter_parrain(p_code text) TO service_role;
GRANT ALL ON FUNCTION public.ajouter_parrain(p_code text) TO authenticated;


--
-- Name: FUNCTION annuler_accord(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.annuler_accord(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.annuler_accord(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.annuler_accord(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION apercu_annuaire(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.apercu_annuaire() FROM PUBLIC;
GRANT ALL ON FUNCTION public.apercu_annuaire() TO service_role;
GRANT ALL ON FUNCTION public.apercu_annuaire() TO anon;
GRANT ALL ON FUNCTION public.apercu_annuaire() TO authenticated;


--
-- Name: FUNCTION artisan_concerne(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.artisan_concerne(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.artisan_concerne(p_demande uuid) TO service_role;


--
-- Name: FUNCTION choisir_reponse(p_demande uuid, p_artisan uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.choisir_reponse(p_demande uuid, p_artisan uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.choisir_reponse(p_demande uuid, p_artisan uuid) TO service_role;
GRANT ALL ON FUNCTION public.choisir_reponse(p_demande uuid, p_artisan uuid) TO authenticated;


--
-- Name: FUNCTION code_a_envoyer(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.code_a_envoyer() FROM PUBLIC;
GRANT ALL ON FUNCTION public.code_a_envoyer() TO service_role;
GRANT ALL ON FUNCTION public.code_a_envoyer() TO authenticated;


--
-- Name: FUNCTION compte_ok(p_compte uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.compte_ok(p_compte uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.compte_ok(p_compte uuid) TO service_role;


--
-- Name: FUNCTION compte_verifie(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.compte_verifie() FROM PUBLIC;
GRANT ALL ON FUNCTION public.compte_verifie() TO service_role;
GRANT ALL ON FUNCTION public.compte_verifie() TO authenticated;


--
-- Name: FUNCTION contact_demande(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.contact_demande(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.contact_demande(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.contact_demande(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION demandes_pour_moi(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.demandes_pour_moi() FROM PUBLIC;
GRANT ALL ON FUNCTION public.demandes_pour_moi() TO service_role;
GRANT ALL ON FUNCTION public.demandes_pour_moi() TO authenticated;


--
-- Name: FUNCTION essai_ouvert(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.essai_ouvert() FROM PUBLIC;
GRANT ALL ON FUNCTION public.essai_ouvert() TO service_role;


--
-- Name: FUNCTION est_admin(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.est_admin() FROM PUBLIC;
GRANT ALL ON FUNCTION public.est_admin() TO service_role;
GRANT ALL ON FUNCTION public.est_admin() TO authenticated;


--
-- Name: FUNCTION exiger_admin(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.exiger_admin() FROM PUBLIC;
GRANT ALL ON FUNCTION public.exiger_admin() TO service_role;


--
-- Name: FUNCTION garder_numero_verifie(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.garder_numero_verifie() FROM PUBLIC;
GRANT ALL ON FUNCTION public.garder_numero_verifie() TO service_role;


--
-- Name: FUNCTION message_whatsapp_recu(p_numero text, p_texte text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.message_whatsapp_recu(p_numero text, p_texte text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.message_whatsapp_recu(p_numero text, p_texte text) TO service_role;


--
-- Name: FUNCTION mon_parrainage(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.mon_parrainage() FROM PUBLIC;
GRANT ALL ON FUNCTION public.mon_parrainage() TO service_role;
GRANT ALL ON FUNCTION public.mon_parrainage() TO authenticated;


--
-- Name: FUNCTION nom_court(p_nom text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.nom_court(p_nom text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.nom_court(p_nom text) TO service_role;
GRANT ALL ON FUNCTION public.nom_court(p_nom text) TO anon;
GRANT ALL ON FUNCTION public.nom_court(p_nom text) TO authenticated;


--
-- Name: FUNCTION noter_artisan(p_demande uuid, p_qualite integer, p_ponctualite integer, p_prix integer, p_proprete integer, p_commentaire text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.noter_artisan(p_demande uuid, p_qualite integer, p_ponctualite integer, p_prix integer, p_proprete integer, p_commentaire text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.noter_artisan(p_demande uuid, p_qualite integer, p_ponctualite integer, p_prix integer, p_proprete integer, p_commentaire text) TO service_role;
GRANT ALL ON FUNCTION public.noter_artisan(p_demande uuid, p_qualite integer, p_ponctualite integer, p_prix integer, p_proprete integer, p_commentaire text) TO authenticated;


--
-- Name: FUNCTION noter_journal(p_action text, p_cible text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.noter_journal(p_action text, p_cible text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.noter_journal(p_action text, p_cible text) TO service_role;


--
-- Name: FUNCTION numero_ok(p_compte uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.numero_ok(p_compte uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.numero_ok(p_compte uuid) TO service_role;


--
-- Name: FUNCTION refuser_compte_bloque(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.refuser_compte_bloque() FROM PUBLIC;
GRANT ALL ON FUNCTION public.refuser_compte_bloque() TO service_role;


--
-- Name: FUNCTION repondre(p_demande uuid, p_prix integer, p_message text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.repondre(p_demande uuid, p_prix integer, p_message text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.repondre(p_demande uuid, p_prix integer, p_message text) TO service_role;
GRANT ALL ON FUNCTION public.repondre(p_demande uuid, p_prix integer, p_message text) TO authenticated;


--
-- Name: FUNCTION retirer_reponse(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.retirer_reponse(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.retirer_reponse(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.retirer_reponse(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION revoir_artisan_modifie(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.revoir_artisan_modifie() FROM PUBLIC;
GRANT ALL ON FUNCTION public.revoir_artisan_modifie() TO service_role;


--
-- Name: FUNCTION terminer_demande(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.terminer_demande(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.terminer_demande(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.terminer_demande(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION trophee_de(p_user uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.trophee_de(p_user uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.trophee_de(p_user uuid) TO service_role;
GRANT ALL ON FUNCTION public.trophee_de(p_user uuid) TO anon;
GRANT ALL ON FUNCTION public.trophee_de(p_user uuid) TO authenticated;


--
-- Name: FUNCTION valider_parrainage_artisan(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.valider_parrainage_artisan() FROM PUBLIC;
GRANT ALL ON FUNCTION public.valider_parrainage_artisan() TO service_role;


--
-- Name: FUNCTION valider_parrainage_client(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.valider_parrainage_client() FROM PUBLIC;
GRANT ALL ON FUNCTION public.valider_parrainage_client() TO service_role;


--
-- Name: FUNCTION verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text) TO service_role;
GRANT ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean, p_motif text) TO authenticated;


--
-- Name: FUNCTION verifier_numero(p_code text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.verifier_numero(p_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.verifier_numero(p_code text) TO service_role;
GRANT ALL ON FUNCTION public.verifier_numero(p_code text) TO authenticated;


--
-- Name: TABLE administrateurs; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.administrateurs TO service_role;


--
-- Name: TABLE artisans; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.artisans TO service_role;
GRANT SELECT ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.nom; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(nom),UPDATE(nom) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.metier; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(metier),UPDATE(metier) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.ville; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(ville),UPDATE(ville) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.secteur; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(secteur),UPDATE(secteur) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.quartier; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(quartier),UPDATE(quartier) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.experience; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(experience),UPDATE(experience) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.deplacement_dh; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(deplacement_dh),UPDATE(deplacement_dh) ON TABLE public.artisans TO authenticated;


--
-- Name: COLUMN artisans.presentation; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(presentation),UPDATE(presentation) ON TABLE public.artisans TO authenticated;


--
-- Name: TABLE notes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.notes TO service_role;


--
-- Name: TABLE artisans_publics; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.artisans_publics TO service_role;
GRANT SELECT ON TABLE public.artisans_publics TO authenticated;


--
-- Name: TABLE avis_publics; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.avis_publics TO service_role;
GRANT SELECT ON TABLE public.avis_publics TO authenticated;


--
-- Name: TABLE classement_parrains; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.classement_parrains TO service_role;
GRANT SELECT ON TABLE public.classement_parrains TO anon;
GRANT SELECT ON TABLE public.classement_parrains TO authenticated;


--
-- Name: TABLE codes_a_envoyer; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.codes_a_envoyer TO service_role;


--
-- Name: TABLE codes_numero; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.codes_numero TO service_role;


--
-- Name: TABLE demandes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.demandes TO service_role;
GRANT SELECT,DELETE ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.metier; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(metier) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.ville; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(ville) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.secteur; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(secteur) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.quartier; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(quartier) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.description; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(description) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.delai; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(delai) ON TABLE public.demandes TO authenticated;


--
-- Name: COLUMN demandes.budget_dh; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(budget_dh) ON TABLE public.demandes TO authenticated;


--
-- Name: TABLE journal; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.journal TO service_role;


--
-- Name: TABLE notes_internes; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.notes_internes TO service_role;


--
-- Name: TABLE paliers; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.paliers TO service_role;
GRANT SELECT ON TABLE public.paliers TO anon;
GRANT SELECT ON TABLE public.paliers TO authenticated;


--
-- Name: TABLE parrainages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.parrainages TO service_role;


--
-- Name: TABLE profils; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.profils TO service_role;
GRANT SELECT ON TABLE public.profils TO authenticated;


--
-- Name: COLUMN profils.id; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(id) ON TABLE public.profils TO authenticated;


--
-- Name: COLUMN profils.nom; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(nom),UPDATE(nom) ON TABLE public.profils TO authenticated;


--
-- Name: COLUMN profils.telephone; Type: ACL; Schema: public; Owner: -
--

GRANT INSERT(telephone),UPDATE(telephone) ON TABLE public.profils TO authenticated;


--
-- Name: COLUMN profils.classement_visible; Type: ACL; Schema: public; Owner: -
--

GRANT UPDATE(classement_visible) ON TABLE public.profils TO authenticated;


--
-- Name: TABLE reglages; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.reglages TO service_role;
GRANT SELECT ON TABLE public.reglages TO anon;
GRANT SELECT ON TABLE public.reglages TO authenticated;


--
-- Name: TABLE reponses; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.reponses TO service_role;
GRANT SELECT ON TABLE public.reponses TO authenticated;


--
-- Name: DEFAULT PRIVILEGES FOR FUNCTIONS; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON FUNCTIONS TO service_role;


--
-- Name: DEFAULT PRIVILEGES FOR TABLES; Type: DEFAULT ACL; Schema: public; Owner: -
--

ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public GRANT ALL ON TABLES TO service_role;


--
-- PostgreSQL database dump complete
--


