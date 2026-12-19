-- Snapshot of deployed functions only; dependencies and grants required before restoration.
CREATE OR REPLACE FUNCTION public.check_geocoding_global_quota()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_count integer;
BEGIN
  INSERT INTO public.geocoding_global_usage AS u
    (usage_day, request_count)
  VALUES
    (CURRENT_DATE, 1)
  ON CONFLICT (usage_day)
  DO UPDATE SET
    request_count = u.request_count + 1
  WHERE u.request_count < 2000
  RETURNING request_count INTO v_count;

  RETURN v_count IS NOT NULL;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.check_geocoding_quota(p_user_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_count integer;
BEGIN
  INSERT INTO public.geocoding_usage AS u
    (user_id, usage_day, request_count)
  VALUES
    (p_user_id, CURRENT_DATE, 1)
  ON CONFLICT (user_id, usage_day)
  DO UPDATE SET
    request_count = u.request_count + 1
  WHERE u.request_count < 30
  RETURNING request_count INTO v_count;

  RETURN v_count IS NOT NULL;
END;
$function$
;

CREATE OR REPLACE FUNCTION public.rechercher_quartiers(p_commune text, p_recherche text DEFAULT ''::text)
 RETURNS TABLE(id bigint, nom text, commune text, type text, score real)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'extensions'
AS $function$
WITH recherche AS (
    SELECT lower(unaccent(trim(
        coalesce(p_recherche, '')
    ))) AS terme
),
resultats AS (
    SELECT
        q.id,
        q.nom,
        q.commune,
        q.type,
        GREATEST(
            similarity(
                lower(unaccent(q.nom)), r.terme
            ),
            COALESCE((
                SELECT MAX(similarity(
                    lower(unaccent(a)), r.terme
                ))
                FROM unnest(q.alias) AS a
            ), 0),
            CASE
                WHEN r.terme = '' THEN 1.0
                WHEN starts_with(
                    lower(unaccent(q.nom)), r.terme
                ) THEN 0.9
                ELSE 0.0
            END
        )::real AS score
    FROM public.quartiers_kinshasa q
    CROSS JOIN recherche r
    WHERE q.actif = true
    AND q.ville = 'Kinshasa'
    AND lower(unaccent(q.commune)) =
        lower(unaccent(trim(p_commune)))
)
SELECT
    r.id, r.nom, r.commune, r.type, r.score
FROM resultats r
WHERE r.score >= 0.25
ORDER BY r.score DESC, r.nom
LIMIT 100;
$function$
;