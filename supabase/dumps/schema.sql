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
-- Name: artisans_a_verifier(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.artisans_a_verifier() RETURNS TABLE(id uuid, nom text, nom_complet text, telephone text, metier text, ville text, quartier text, experience smallint, presentation text, statut text, identite_verifiee boolean, metier_verifie boolean, references_verifiees boolean)
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select a.id, a.nom, p.nom, p.telephone, a.metier, a.ville, coalesce(a.quartier, a.secteur), a.experience, a.presentation,
    a.statut, a.identite_verifiee, a.metier_verifie, a.references_verifiees
  from public.artisans a join public.profils p on p.id = a.user_id
  where public.est_admin() and not a.exemple
  order by a.statut <> 'en_attente', a.cree_le;
$$;


--
-- Name: choisir_artisan(uuid, uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.choisir_artisan(p_demande uuid, p_artisan uuid) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
declare v_exemple boolean;
begin
  select a.exemple into v_exemple from public.artisans a join public.demandes d on d.id = p_demande
    where a.id = p_artisan and a.statut = 'valide' and a.metier = d.metier and a.user_id <> d.client_id;
  if v_exemple is null then raise exception 'Cet artisan ne peut pas être choisi pour cette demande'; end if;
  -- Un artisan d'exemple accepte tout seul, pour pouvoir essayer le parcours.
  update public.demandes set artisan_id = p_artisan, etape = case when v_exemple then 'acceptee' else 'artisan_choisi' end
    where id = p_demande and client_id = auth.uid() and etape = 'publiee';
  if not found then raise exception 'Demande introuvable ou déjà attribuée'; end if;
end $$;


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
-- Name: est_admin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.est_admin() RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select exists (select 1 from public.administrateurs where user_id = auth.uid());
$$;


--
-- Name: est_artisan_pour(text, text); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.est_artisan_pour(p_metier text, p_ville text) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select exists (select 1 from public.artisans
    where user_id = auth.uid() and statut = 'valide' and metier = p_metier and ville = p_ville);
$$;


--
-- Name: est_mon_profil_artisan(uuid); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.est_mon_profil_artisan(p_artisan uuid) RETURNS boolean
    LANGUAGE sql STABLE SECURITY DEFINER
    SET search_path TO ''
    AS $$
  select exists (select 1 from public.artisans where id = p_artisan and user_id = auth.uid());
$$;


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
-- Name: repondre_demande(uuid, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.repondre_demande(p_demande uuid, p_accepte boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  update public.demandes set
    etape = case when p_accepte then 'acceptee' else 'publiee' end,
    artisan_id = case when p_accepte then artisan_id end
  where id = p_demande and etape = 'artisan_choisi' and public.est_mon_profil_artisan(artisan_id);
  if not found then raise exception 'Demande introuvable ou déjà traitée'; end if;
end $$;


--
-- Name: revoir_artisan_modifie(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.revoir_artisan_modifie() RETURNS trigger
    LANGUAGE plpgsql
    SET search_path TO ''
    AS $$
begin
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
  if not found then raise exception 'L''artisan doit d''abord accepter la demande'; end if;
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
-- Name: verifier_artisan(uuid, text, boolean, boolean, boolean); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean) RETURNS void
    LANGUAGE plpgsql SECURITY DEFINER
    SET search_path TO ''
    AS $$
begin
  if not public.est_admin() then raise exception 'Réservé aux administrateurs'; end if;
  update public.artisans set statut = p_statut, identite_verifiee = p_identite,
    metier_verifie = p_metier, references_verifiees = p_references where id = p_artisan;
  if not found then raise exception 'Artisan introuvable'; end if;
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
    CONSTRAINT artisans_deplacement_dh_check CHECK (((deplacement_dh >= 0) AND (deplacement_dh <= 5000))),
    CONSTRAINT artisans_experience_check CHECK (((experience >= 0) AND (experience <= 60))),
    CONSTRAINT artisans_metier_check CHECK ((metier = ANY (ARRAY['Plombier'::text, 'Électricien'::text, 'Peintre'::text, 'Menuisier'::text, 'Maçon'::text, 'Carreleur'::text, 'Climatisation'::text, 'Serrurier'::text]))),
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
          WHERE (notes.artisan_id = a.id)) n)
  WHERE (a.statut = 'valide'::text);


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
  WHERE (a.statut = 'valide'::text);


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
    CONSTRAINT demandes_delai_check CHECK ((char_length(delai) <= 40)),
    CONSTRAINT demandes_description_check CHECK (((char_length(description) >= 3) AND (char_length(description) <= 500))),
    CONSTRAINT demandes_etape_check CHECK ((etape = ANY (ARRAY['publiee'::text, 'artisan_choisi'::text, 'acceptee'::text, 'terminee'::text, 'notee'::text]))),
    CONSTRAINT demandes_metier_check CHECK ((metier = ANY (ARRAY['Plombier'::text, 'Électricien'::text, 'Peintre'::text, 'Menuisier'::text, 'Maçon'::text, 'Carreleur'::text, 'Climatisation'::text, 'Serrurier'::text]))),
    CONSTRAINT demandes_ville_check CHECK ((ville = ANY (ARRAY['Agadir'::text, 'Casablanca'::text, 'Fès'::text, 'Marrakech'::text, 'Meknès'::text, 'Oujda'::text, 'Rabat'::text, 'Tanger'::text, 'Témara'::text])))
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
    telephone text NOT NULL,
    cree_le timestamp with time zone DEFAULT now() NOT NULL,
    exemple boolean DEFAULT false NOT NULL,
    code_parrainage text DEFAULT upper(substr(md5((gen_random_uuid())::text), 1, 7)) NOT NULL,
    classement_visible boolean DEFAULT false NOT NULL,
    CONSTRAINT profils_nom_check CHECK (((char_length(nom) >= 2) AND (char_length(nom) <= 60))),
    CONSTRAINT profils_telephone_check CHECK ((telephone ~ '^\+?[0-9]{9,15}$'::text))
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
-- Name: demandes demandes_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.demandes
    ADD CONSTRAINT demandes_pkey PRIMARY KEY (id);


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
-- Name: artisans artisans_modifies; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER artisans_modifies BEFORE UPDATE OF nom, metier ON public.artisans FOR EACH ROW EXECUTE FUNCTION public.revoir_artisan_modifie();


--
-- Name: artisans artisans_parrainage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER artisans_parrainage AFTER UPDATE OF statut ON public.artisans FOR EACH ROW EXECUTE FUNCTION public.valider_parrainage_artisan();


--
-- Name: notes notes_parrainage; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notes_parrainage AFTER INSERT ON public.notes FOR EACH ROW EXECUTE FUNCTION public.valider_parrainage_client();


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
-- Name: administrateurs; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.administrateurs ENABLE ROW LEVEL SECURITY;

--
-- Name: artisans; Type: ROW SECURITY; Schema: public; Owner: -
--

ALTER TABLE public.artisans ENABLE ROW LEVEL SECURITY;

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
-- Name: demandes lire les demandes qui me concernent; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire les demandes qui me concernent" ON public.demandes FOR SELECT TO authenticated USING (((client_id = ( SELECT auth.uid() AS uid)) OR ( SELECT public.est_admin() AS est_admin) OR public.est_mon_profil_artisan(artisan_id) OR ((etape = 'publiee'::text) AND public.est_artisan_pour(metier, ville))));


--
-- Name: paliers lire les paliers; Type: POLICY; Schema: public; Owner: -
--

CREATE POLICY "lire les paliers" ON public.paliers FOR SELECT TO anon, authenticated USING (true);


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
-- Name: FUNCTION ajouter_parrain(p_code text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.ajouter_parrain(p_code text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.ajouter_parrain(p_code text) TO service_role;
GRANT ALL ON FUNCTION public.ajouter_parrain(p_code text) TO authenticated;


--
-- Name: FUNCTION artisans_a_verifier(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.artisans_a_verifier() FROM PUBLIC;
GRANT ALL ON FUNCTION public.artisans_a_verifier() TO service_role;
GRANT ALL ON FUNCTION public.artisans_a_verifier() TO authenticated;


--
-- Name: FUNCTION choisir_artisan(p_demande uuid, p_artisan uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.choisir_artisan(p_demande uuid, p_artisan uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.choisir_artisan(p_demande uuid, p_artisan uuid) TO service_role;
GRANT ALL ON FUNCTION public.choisir_artisan(p_demande uuid, p_artisan uuid) TO authenticated;


--
-- Name: FUNCTION contact_demande(p_demande uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.contact_demande(p_demande uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.contact_demande(p_demande uuid) TO service_role;
GRANT ALL ON FUNCTION public.contact_demande(p_demande uuid) TO authenticated;


--
-- Name: FUNCTION est_admin(); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.est_admin() FROM PUBLIC;
GRANT ALL ON FUNCTION public.est_admin() TO service_role;
GRANT ALL ON FUNCTION public.est_admin() TO authenticated;


--
-- Name: FUNCTION est_artisan_pour(p_metier text, p_ville text); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.est_artisan_pour(p_metier text, p_ville text) FROM PUBLIC;
GRANT ALL ON FUNCTION public.est_artisan_pour(p_metier text, p_ville text) TO service_role;
GRANT ALL ON FUNCTION public.est_artisan_pour(p_metier text, p_ville text) TO authenticated;


--
-- Name: FUNCTION est_mon_profil_artisan(p_artisan uuid); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.est_mon_profil_artisan(p_artisan uuid) FROM PUBLIC;
GRANT ALL ON FUNCTION public.est_mon_profil_artisan(p_artisan uuid) TO service_role;
GRANT ALL ON FUNCTION public.est_mon_profil_artisan(p_artisan uuid) TO authenticated;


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
-- Name: FUNCTION repondre_demande(p_demande uuid, p_accepte boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.repondre_demande(p_demande uuid, p_accepte boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.repondre_demande(p_demande uuid, p_accepte boolean) TO service_role;
GRANT ALL ON FUNCTION public.repondre_demande(p_demande uuid, p_accepte boolean) TO authenticated;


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
-- Name: FUNCTION verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean); Type: ACL; Schema: public; Owner: -
--

REVOKE ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean) FROM PUBLIC;
GRANT ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean) TO service_role;
GRANT ALL ON FUNCTION public.verifier_artisan(p_artisan uuid, p_statut text, p_identite boolean, p_metier boolean, p_references boolean) TO authenticated;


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
GRANT SELECT ON TABLE public.artisans_publics TO anon;
GRANT SELECT ON TABLE public.artisans_publics TO authenticated;


--
-- Name: TABLE avis_publics; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.avis_publics TO service_role;
GRANT SELECT ON TABLE public.avis_publics TO anon;
GRANT SELECT ON TABLE public.avis_publics TO authenticated;


--
-- Name: TABLE classement_parrains; Type: ACL; Schema: public; Owner: -
--

GRANT ALL ON TABLE public.classement_parrains TO service_role;
GRANT SELECT ON TABLE public.classement_parrains TO anon;
GRANT SELECT ON TABLE public.classement_parrains TO authenticated;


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


