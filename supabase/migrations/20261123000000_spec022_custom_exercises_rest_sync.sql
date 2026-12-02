-- 20261123000000_spec022_custom_exercises_rest_sync.sql
-- Spec 022 / T-006: réplica remota de personalizados, preferencias de
-- catálogo, countdown por ejercicio, imágenes privadas y estado de sync.
-- Una única migración por tarea. Se redacta y revisa localmente; no se aplica
-- a un proyecto hosted sin autorización, credenciales y evidencia específicas.

-- ------------------------------------------------------------------
-- 0. VALIDADOR INMUTABLE DE ARRAYS MUSCULARES
--    PostgreSQL prohíbe subconsultas dentro de una expresión CHECK.
--    Array de strings, sin duplicados canónicos (lower/btrim) y sin
--    equivalencia con el objetivo (docs/db.md §1/§3) se validan aqui,
--    en una funcion SQL IMMUTABLE STRICT; los CHECK solo la invocan.
-- ------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.spec022_muscle_array_valid(
    value jsonb,
    target text
)
RETURNS boolean
LANGUAGE sql
IMMUTABLE
STRICT
SET search_path TO ''
AS $$
    SELECT jsonb_typeof(value) = 'array'
       AND NOT EXISTS (
           SELECT 1
           FROM jsonb_array_elements(value) AS e
           WHERE jsonb_typeof(e.value) <> 'string'
              OR lower(btrim(e.value #>> '{}')) = ''
              OR lower(btrim(e.value #>> '{}')) = lower(btrim(target))
       )
       AND (
           SELECT count(DISTINCT lower(btrim(e.value #>> '{}')))
           FROM jsonb_array_elements(value) AS e
           WHERE jsonb_typeof(e.value) = 'string'
       ) = jsonb_array_length(value);
$$;

REVOKE ALL ON FUNCTION public.spec022_muscle_array_valid(jsonb, text)
    FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.spec022_muscle_array_valid(jsonb, text)
    TO authenticated;

-- ------------------------------------------------------------------
-- 1. PERSONALIZADOS REMOTOS (docs/db.md §4)
-- ------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.custom_exercises (
    id text NOT NULL,
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    name text NOT NULL,
    body_part text NOT NULL,
    equipment text NOT NULL,
    target text NOT NULL,
    muscle_group text NOT NULL,
    secondary_muscles jsonb NOT NULL DEFAULT '[]'::jsonb,
    rest_seconds integer NOT NULL DEFAULT 90,
    image_path text,
    image_mime_type text,
    client_updated_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT custom_exercises_pkey PRIMARY KEY (id),
    CONSTRAINT custom_exercises_id_format
        CHECK (id ~ '^custom_[0-9a-fA-F-]+$'),
    CONSTRAINT custom_exercises_trimmed
        CHECK (length(btrim(name)) > 0
            AND length(btrim(body_part)) > 0
            AND length(btrim(equipment)) > 0
            AND length(btrim(target)) > 0
            AND length(btrim(muscle_group)) > 0),
    CONSTRAINT custom_exercises_secondary_array
        CHECK (public.spec022_muscle_array_valid(secondary_muscles, target)),
    CONSTRAINT custom_exercises_rest_range
        CHECK (rest_seconds BETWEEN 15 AND 300),
    CONSTRAINT custom_exercises_mime
        CHECK (image_mime_type IS NULL
            OR image_mime_type IN ('image/jpeg', 'image/png', 'image/webp')),
    CONSTRAINT custom_exercises_image_path
        CHECK (image_path IS NULL
            OR image_path = user_id::text || '/' || id)
);

CREATE INDEX IF NOT EXISTS custom_exercises_user_name_idx
    ON public.custom_exercises (user_id, name);

DROP TRIGGER IF EXISTS trg_custom_exercises_updated_at
    ON public.custom_exercises;
CREATE TRIGGER trg_custom_exercises_updated_at
    BEFORE UPDATE ON public.custom_exercises
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.custom_exercises ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS custom_exercises_select_own ON public.custom_exercises;
CREATE POLICY custom_exercises_select_own ON public.custom_exercises
    FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS custom_exercises_insert_own ON public.custom_exercises;
CREATE POLICY custom_exercises_insert_own ON public.custom_exercises
    FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS custom_exercises_update_own ON public.custom_exercises;
CREATE POLICY custom_exercises_update_own ON public.custom_exercises
    FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS custom_exercises_delete_own ON public.custom_exercises;
CREATE POLICY custom_exercises_delete_own ON public.custom_exercises
    FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

REVOKE ALL ON TABLE public.custom_exercises FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON TABLE public.custom_exercises TO authenticated;

-- ------------------------------------------------------------------
-- 2. PREFERENCIAS DE CATÁLOGO REMOTAS (docs/db.md §1)
-- ------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.exercise_preferences (
    id uuid NOT NULL,
    user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
    exercise_id text NOT NULL,
    rest_seconds integer,
    target text,
    muscle_group text,
    secondary_muscles jsonb,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT exercise_preferences_pkey PRIMARY KEY (id),
    CONSTRAINT exercise_preferences_unique UNIQUE (user_id, exercise_id),
    CONSTRAINT exercise_preferences_rest_range
        CHECK (rest_seconds IS NULL OR rest_seconds BETWEEN 15 AND 300),
    CONSTRAINT exercise_preferences_muscle_triplet
        CHECK ((target IS NULL AND muscle_group IS NULL
                AND secondary_muscles IS NULL)
            OR (target IS NOT NULL AND muscle_group IS NOT NULL
                AND secondary_muscles IS NOT NULL)),
    CONSTRAINT exercise_preferences_secondary_array
        CHECK (secondary_muscles IS NULL
            OR public.spec022_muscle_array_valid(
                secondary_muscles, coalesce(target, ''))),
    CONSTRAINT exercise_preferences_not_empty
        CHECK (rest_seconds IS NOT NULL OR target IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS exercise_preferences_user_exercise_idx
    ON public.exercise_preferences (user_id, exercise_id);
CREATE INDEX IF NOT EXISTS exercise_preferences_user_updated_idx
    ON public.exercise_preferences (user_id, updated_at DESC);

DROP TRIGGER IF EXISTS trg_exercise_preferences_updated_at
    ON public.exercise_preferences;
CREATE TRIGGER trg_exercise_preferences_updated_at
    BEFORE UPDATE ON public.exercise_preferences
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

ALTER TABLE public.exercise_preferences ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS exercise_preferences_select_own
    ON public.exercise_preferences;
CREATE POLICY exercise_preferences_select_own ON public.exercise_preferences
    FOR SELECT TO authenticated
    USING ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS exercise_preferences_insert_own
    ON public.exercise_preferences;
CREATE POLICY exercise_preferences_insert_own ON public.exercise_preferences
    FOR INSERT TO authenticated
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS exercise_preferences_update_own
    ON public.exercise_preferences;
CREATE POLICY exercise_preferences_update_own ON public.exercise_preferences
    FOR UPDATE TO authenticated
    USING ((select auth.uid()) = user_id)
    WITH CHECK ((select auth.uid()) = user_id);

DROP POLICY IF EXISTS exercise_preferences_delete_own
    ON public.exercise_preferences;
CREATE POLICY exercise_preferences_delete_own ON public.exercise_preferences
    FOR DELETE TO authenticated
    USING ((select auth.uid()) = user_id);

REVOKE ALL ON TABLE public.exercise_preferences FROM anon;
GRANT SELECT, INSERT, UPDATE, DELETE
    ON TABLE public.exercise_preferences TO authenticated;

-- ------------------------------------------------------------------
-- 3. COUNTDOWN POR EJERCICIO (docs/db.md §2)
--    Solo workout_exercises. workout_sets.rest_seconds sigue siendo
--    planificación y los campos globales de workouts quedan legacy locales.
-- ------------------------------------------------------------------

ALTER TABLE public.workout_exercises
    ADD COLUMN IF NOT EXISTS rest_ends_at timestamptz;
ALTER TABLE public.workout_exercises
    ADD COLUMN IF NOT EXISTS rest_paused_seconds integer;

ALTER TABLE public.workout_exercises
    DROP CONSTRAINT IF EXISTS workout_exercises_paused_nonnegative;
ALTER TABLE public.workout_exercises
    ADD CONSTRAINT workout_exercises_paused_nonnegative
        CHECK (rest_paused_seconds IS NULL OR rest_paused_seconds >= 0);

ALTER TABLE public.workout_exercises
    DROP CONSTRAINT IF EXISTS workout_exercises_timer_exclusive;
ALTER TABLE public.workout_exercises
    ADD CONSTRAINT workout_exercises_timer_exclusive
        CHECK (rest_ends_at IS NULL OR rest_paused_seconds IS NULL);

-- La whitelist de T-006 ya incluye estas columnas; RLS y updated_at
-- de workout_exercises son las vigentes desde 0002 y no se modifican.

-- ------------------------------------------------------------------
-- 4. BUCKET PRIVADO DE IMÁGENES (docs/db.md §5)
-- ------------------------------------------------------------------

INSERT INTO storage.buckets
    (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
    'custom-exercise-images',
    'custom-exercise-images',
    false,
    2097152,
    ARRAY['image/jpeg', 'image/png', 'image/webp']
)
ON CONFLICT (id) DO UPDATE SET
    public = EXCLUDED.public,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

-- Upsert de Storage exige SELECT + INSERT + UPDATE. Las cuatro políticas
-- usan bucket_id y la primera carpeta del Auth UID; WITH CHECK de UPDATE
-- impide mover el objeto a otra carpeta (USING ya la exige también).
DROP POLICY IF EXISTS custom_exercise_images_select_own ON storage.objects;
CREATE POLICY custom_exercise_images_select_own ON storage.objects
    FOR SELECT TO authenticated
    USING (bucket_id = 'custom-exercise-images'
        AND (storage.foldername(name))[1] = (select auth.uid())::text);

DROP POLICY IF EXISTS custom_exercise_images_insert_own ON storage.objects;
CREATE POLICY custom_exercise_images_insert_own ON storage.objects
    FOR INSERT TO authenticated
    WITH CHECK (bucket_id = 'custom-exercise-images'
        AND (storage.foldername(name))[1] = (select auth.uid())::text);

DROP POLICY IF EXISTS custom_exercise_images_update_own ON storage.objects;
CREATE POLICY custom_exercise_images_update_own ON storage.objects
    FOR UPDATE TO authenticated
    USING (bucket_id = 'custom-exercise-images'
        AND (storage.foldername(name))[1] = (select auth.uid())::text)
    WITH CHECK (bucket_id = 'custom-exercise-images'
        AND (storage.foldername(name))[1] = (select auth.uid())::text);

DROP POLICY IF EXISTS custom_exercise_images_delete_own ON storage.objects;
CREATE POLICY custom_exercise_images_delete_own ON storage.objects
    FOR DELETE TO authenticated
    USING (bucket_id = 'custom-exercise-images'
        AND (storage.foldername(name))[1] = (select auth.uid())::text);

-- ------------------------------------------------------------------
-- 5. CLAIM COMPLETO (docs/db.md §7)
--    SECURITY DEFINER conserva todas las reasignaciones vigentes y añade
--    customs/preferencias. No registra IDs ni credenciales.
-- ------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.claim_local_data(p_local_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'claim_local_data requiere sesion iniciada'
      using errcode = '42501';
  end if;

  if p_local_user_id is null then
    raise exception 'claim_local_data requiere un identificador local'
      using errcode = '22023';
  end if;

  if p_local_user_id = v_uid then
    return;
  end if;

  if exists (
    select 1
    from auth.users u
    where u.id = p_local_user_id
  ) then
    raise exception 'claim_local_data no puede reclamar una identidad Auth existente'
      using errcode = '42501';
  end if;

  update public.workouts
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.workout_exercises
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.workout_sets
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.routines
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.routine_exercises
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.routine_sets
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.goals
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.body_metrics
    set user_id = v_uid
    where user_id = p_local_user_id;

  update public.progress_photos
    set user_id = v_uid
    where user_id = p_local_user_id;

  -- Personalizados: la clave canónica de Storage se reescribe con el
  -- Auth UID real, nunca con el identificador local del payload.
  update public.custom_exercises
    set user_id = v_uid,
        image_path = case
          when image_path is null then null
          else v_uid::text || '/' || id
        end
    where user_id = p_local_user_id;

  -- Colisión de preferencia (user_id, exercise_id): gana de forma
  -- determinista la fila con updated_at del servidor más reciente; en
  -- empate conserva la ya vinculada a v_uid. Nunca viola la unicidad.
  delete from public.exercise_preferences p
  where p.user_id = p_local_user_id
    and exists (
      select 1 from public.exercise_preferences w
      where w.user_id = v_uid
        and w.exercise_id = p.exercise_id
        and w.updated_at >= p.updated_at
    );

  delete from public.exercise_preferences w
  where w.user_id = v_uid
    and exists (
      select 1 from public.exercise_preferences p
      where p.user_id = p_local_user_id
        and p.exercise_id = w.exercise_id
        and p.updated_at > w.updated_at
    );

  update public.exercise_preferences
    set user_id = v_uid
    where user_id = p_local_user_id;

  -- La PK de profiles es el id de auth.users, así que si ya existe una fila
  -- para v_uid el update rompería la clave primaria y se deja como está.
  update public.profiles p
    set id = v_uid
    where p.id = p_local_user_id
      and not exists (select 1 from public.profiles x where x.id = v_uid);
end;
$$;

REVOKE ALL ON FUNCTION public.claim_local_data(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.claim_local_data(uuid) TO authenticated;
