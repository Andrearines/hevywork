import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String migrationPath =
    'supabase/migrations/20261123000000_spec022_custom_exercises_rest_sync.sql';

void main() {
  late String sql;

  setUp(() {
    sql = File(migrationPath).readAsStringSync();
  });

  test('existe una única migración 022 y no hay otra nueva', () {
    final directory = Directory('supabase/migrations');
    final spec022 = directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.contains('spec022'))
        .toList();
    expect(spec022, hasLength(1));
    expect(spec022.single.path, endsWith(migrationPath.split('/').last));
  });

  group('custom_exercises', () {
    test('tabla, columnas y checks del contrato', () {
      expect(
        sql,
        contains('CREATE TABLE IF NOT EXISTS public.custom_exercises'),
      );
      for (final column in const [
        'id text NOT NULL',
        'user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE',
        'secondary_muscles jsonb NOT NULL DEFAULT',
        'rest_seconds integer NOT NULL DEFAULT 90',
        'image_path text',
        'image_mime_type text',
        'client_updated_at timestamptz',
        'created_at timestamptz NOT NULL DEFAULT now()',
        'updated_at timestamptz NOT NULL DEFAULT now()',
      ]) {
        expect(sql, contains(column));
      }
      expect(sql, contains('custom_exercises_id_format'));
      expect(sql, contains('custom_exercises_trimmed'));
      expect(sql, contains('custom_exercises_secondary_array'));
      expect(sql, contains('custom_exercises_rest_range'));
      expect(sql, contains('BETWEEN 15 AND 300'));
      expect(sql, contains('custom_exercises_mime'));
      expect(
        sql,
        contains(
          "image_mime_type IN ('image/jpeg', 'image/png', 'image/webp')",
        ),
      );
      expect(sql, contains('custom_exercises_image_path'));
      expect(sql, contains("user_id::text || '/' || id"));
    });

    test('índice, trigger y RLS completa con GRANT mínimos', () {
      expect(sql, contains('custom_exercises_user_name_idx'));
      expect(sql, contains('ON public.custom_exercises (user_id, name)'));
      expect(sql, contains('trg_custom_exercises_updated_at'));
      expect(
        sql,
        contains(
          'ALTER TABLE public.custom_exercises ENABLE ROW LEVEL SECURITY',
        ),
      );
      for (final action in const ['SELECT', 'INSERT', 'UPDATE', 'DELETE']) {
        expect(
          sql,
          contains(
            'CREATE POLICY custom_exercises_${action.toLowerCase()}_own',
          ),
        );
      }
      expect(sql, contains('FOR UPDATE TO authenticated'));
      expect(sql, contains('WITH CHECK ((select auth.uid()) = user_id)'));
      expect(
        sql,
        contains('REVOKE ALL ON TABLE public.custom_exercises FROM anon'),
      );
      expect(
        sql,
        contains(
          'GRANT SELECT, INSERT, UPDATE, DELETE\n    ON TABLE public.custom_exercises TO authenticated',
        ),
      );
    });
  });

  group('exercise_preferences', () {
    test('unicidad, checks, jsonb array y fila no vacía', () {
      expect(
        sql,
        contains('CREATE TABLE IF NOT EXISTS public.exercise_preferences'),
      );
      expect(
        sql,
        contains(
          'CONSTRAINT exercise_preferences_unique UNIQUE (user_id, exercise_id)',
        ),
      );
      expect(sql, contains('exercise_preferences_rest_range'));
      expect(sql, contains('exercise_preferences_muscle_triplet'));
      expect(sql, contains('exercise_preferences_secondary_array'));
      expect(sql, contains('exercise_preferences_not_empty'));
      expect(sql, contains('jsonb_typeof(value) = \'array\''));
      expect(sql, contains('public.spec022_muscle_array_valid('));
      expect(sql, contains('rest_seconds IS NOT NULL OR target IS NOT NULL'));
      expect(sql, contains('exercise_preferences_user_exercise_idx'));
      expect(
        sql,
        contains('ON public.exercise_preferences (user_id, exercise_id)'),
      );
      expect(sql, contains('trg_exercise_preferences_updated_at'));
    });

    test('RLS y GRANT', () {
      expect(
        sql,
        contains(
          'ALTER TABLE public.exercise_preferences ENABLE ROW LEVEL SECURITY',
        ),
      );
      for (final action in const ['SELECT', 'INSERT', 'UPDATE', 'DELETE']) {
        expect(
          sql,
          contains('exercise_preferences_${action.toLowerCase()}_own'),
        );
      }
      expect(
        sql,
        contains('REVOKE ALL ON TABLE public.exercise_preferences FROM anon'),
      );
      expect(
        sql,
        contains('ON TABLE public.exercise_preferences TO authenticated'),
      );
    });
  });

  group('countdown', () {
    test('solo workout_exercises recibe los dos timers', () {
      expect(
        sql,
        contains(
          'ALTER TABLE public.workout_exercises\n    ADD COLUMN IF NOT EXISTS rest_ends_at timestamptz',
        ),
      );
      expect(
        sql,
        contains(
          'ALTER TABLE public.workout_exercises\n    ADD COLUMN IF NOT EXISTS rest_paused_seconds integer',
        ),
      );
      expect(sql, contains('workout_exercises_paused_nonnegative'));
      expect(sql, contains('rest_paused_seconds >= 0'));
      expect(sql, contains('workout_exercises_timer_exclusive'));
      expect(
        sql,
        contains('rest_ends_at IS NULL OR rest_paused_seconds IS NULL'),
      );
      expect(
        sql,
        isNot(contains('ALTER TABLE public.workouts\n    ADD COLUMN')),
      );
      expect(
        sql,
        isNot(
          contains(
            'ALTER TABLE public.workout_sets\n    DROP COLUMN rest_seconds',
          ),
        ),
      );
    });
  });

  group('Storage', () {
    test('bucket privado, 2 MiB y MIME aprobados', () {
      expect(sql, contains("'custom-exercise-images'"));
      expect(sql, contains('false,\n    2097152'));
      expect(sql, contains("ARRAY['image/jpeg', 'image/png', 'image/webp']"));
      expect(sql, contains('ON CONFLICT (id) DO UPDATE SET'));
    });

    test(
      'cuatro policies por carpeta Auth y upsert con SELECT+INSERT+UPDATE',
      () {
        for (final action in const ['SELECT', 'INSERT', 'UPDATE', 'DELETE']) {
          expect(
            sql,
            contains('custom_exercise_images_${action.toLowerCase()}_own'),
          );
          expect(sql, contains('FOR $action TO authenticated'));
        }
        expect(sql, contains("bucket_id = 'custom-exercise-images'"));
        expect(
          sql,
          contains('(storage.foldername(name))[1] = (select auth.uid())::text'),
        );
        final updatePolicy = sql.substring(
          sql.indexOf('CREATE POLICY custom_exercise_images_update_own'),
          sql.indexOf('CREATE POLICY custom_exercise_images_delete_own'),
        );
        expect(updatePolicy, contains('USING'));
        expect(updatePolicy, contains('WITH CHECK'));
      },
    );

    test('no altera grants de tabla de storage.objects', () {
      expect(sql, isNot(contains('SET ROLE')));
      expect(sql, isNot(contains('SET LOCAL ROLE')));
      expect(sql, isNot(contains('REVOKE ALL ON TABLE storage.objects')));
      expect(
        sql,
        isNot(
          contains(
            'GRANT SELECT, INSERT, UPDATE, DELETE\n'
            '    ON TABLE storage.objects',
          ),
        ),
      );
      expect(sql, isNot(contains('ON TABLE storage.objects TO authenticated')));
      expect(
        'CREATE POLICY custom_exercise_images_'.allMatches(sql),
        hasLength(4),
      );
      expect(sql, contains("'custom-exercise-images'"));
    });
  });

  group('claim_local_data', () {
    const signature =
        'CREATE OR REPLACE FUNCTION public.claim_local_data(p_local_user_id uuid)';
    const requiredGuard = '''  if v_uid is null then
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

''';
    const expectedLegacyDml = '''  update public.workouts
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
''';

    String claimDefinition() {
      final start = sql.indexOf(signature);
      expect(start, greaterThanOrEqualTo(0));
      final end = sql.indexOf(r'$$;', start);
      expect(end, greaterThan(start));
      return sql.substring(start, end);
    }

    int firstDmlStart(String claim) {
      final match = RegExp(
        r'^[ \t]*(?:update|delete)[ \t]+',
        caseSensitive: false,
        multiLine: true,
      ).firstMatch(claim);
      expect(match, isNotNull);
      return match!.start;
    }

    test('NULL exige 22023 y solo el propio UID es no-op', () {
      final claim = claimDefinition();
      expect(
        claim,
        contains(
          "  if p_local_user_id is null then\n"
          "    raise exception 'claim_local_data requiere un identificador local'\n"
          "      using errcode = '22023';\n"
          "  end if;",
        ),
      );
      expect(
        claim,
        contains(
          '  if p_local_user_id = v_uid then\n'
          '    return;\n'
          '  end if;',
        ),
      );
      expect(
        claim,
        isNot(
          contains(
            'if p_local_user_id is null or p_local_user_id = v_uid then',
          ),
        ),
      );
      expect(RegExp(r'\breturn\s*;').allMatches(claim), hasLength(1));
    });

    test('una identidad Auth existente exige 42501 antes del primer DML', () {
      final claim = claimDefinition();
      const authGuard = '''  if exists (
    select 1
    from auth.users u
    where u.id = p_local_user_id
  ) then
    raise exception 'claim_local_data no puede reclamar una identidad Auth existente'
      using errcode = '42501';
  end if;''';
      expect(claim, contains(authGuard));
      final guardStart = claim.indexOf(authGuard);
      expect(guardStart, greaterThanOrEqualTo(0));
      expect(guardStart, lessThan(firstDmlStart(claim)));
    });

    test('el prefijo de guardas es exacto, ordenado y sin bypass', () {
      final claim = claimDefinition();
      const bodyMarker = 'begin\n';
      final bodyStart = claim.indexOf(bodyMarker);
      expect(bodyStart, greaterThanOrEqualTo(0));
      final firstDml = firstDmlStart(claim);
      expect(
        claim.substring(bodyStart + bodyMarker.length, firstDml),
        requiredGuard,
      );
      final guardPrefix = claim.substring(0, firstDml).toLowerCase();
      for (final bypass in const [
        'is_anonymous',
        'email',
        'provider',
        'metadata',
        'auth.jwt',
        'service_role',
        'session_replication_role',
      ]) {
        expect(guardPrefix, isNot(contains(bypass)));
      }
      expect(
        RegExp(
          r'^[ \t]*exception[ \t]+when\b',
          caseSensitive: false,
          multiLine: true,
        ).hasMatch(claim),
        isFalse,
      );
    });

    test('todo el DML legacy y los grants finales permanecen byte a byte', () {
      final claim = claimDefinition();
      final firstDml = firstDmlStart(claim);
      expect(firstDml, claim.indexOf('  update public.workouts'));
      expect(claim.substring(firstDml), expectedLegacyDml);
      final functionEnd = sql.indexOf(r'$$;', sql.indexOf(signature));
      final grantsStart = sql.indexOf(
        'REVOKE ALL ON FUNCTION public.claim_local_data(uuid)',
        functionEnd,
      );
      expect(grantsStart, greaterThan(functionEnd));
      expect(
        sql.substring(grantsStart),
        'REVOKE ALL ON FUNCTION public.claim_local_data(uuid) FROM PUBLIC, anon;\n'
        'GRANT EXECUTE ON FUNCTION public.claim_local_data(uuid) TO authenticated;\n',
      );
    });

    test('conserva todas las reasignaciones vigentes', () {
      expect(
        sql,
        contains(
          'CREATE OR REPLACE FUNCTION public.claim_local_data(p_local_user_id uuid)',
        ),
      );
      expect(sql, contains('SECURITY DEFINER'));
      expect(sql, contains("SET search_path TO ''"));
      expect(sql, contains('if v_uid is null then'));
      expect(
        sql,
        contains("raise exception 'claim_local_data requiere sesion iniciada'"),
      );
      for (final table in const [
        'workouts',
        'workout_exercises',
        'workout_sets',
        'routines',
        'routine_exercises',
        'routine_sets',
        'goals',
        'body_metrics',
        'progress_photos',
        'profiles',
      ]) {
        expect(sql, contains('update public.$table'));
      }
      expect(sql, contains('update public.custom_exercises'));
      expect(sql, contains('update public.exercise_preferences'));
    });

    test('reescribe la clave de imagen con el Auth UID', () {
      expect(sql, contains("v_uid::text || '/' || id"));
      expect(sql, contains('when image_path is null then null'));
    });

    test('colisión de preferencia determinista por updated_at servidor', () {
      expect(sql, contains('delete from public.exercise_preferences p'));
      expect(sql, contains('w.updated_at >= p.updated_at'));
      expect(sql, contains('p.updated_at > w.updated_at'));
    });

    test('EXECUTE mínimo y sin credenciales registradas', () {
      expect(
        sql,
        contains(
          'REVOKE ALL ON FUNCTION public.claim_local_data(uuid) FROM PUBLIC, anon',
        ),
      );
      expect(
        sql,
        contains(
          'GRANT EXECUTE ON FUNCTION public.claim_local_data(uuid) TO authenticated',
        ),
      );
      expect(sql, isNot(contains('raise notice')));
      expect(sql, isNot(contains('service_role')));
    });
  });

  group('validación PostgreSQL de arrays musculares (sin subqueries en CHECK)', () {
    List<String> checkBodies(String source) {
      final bodies = <String>[];
      // Solo CONSTRAINT ... CHECK: las políticas RLS usan `WITH CHECK`, que
      // sí admite subconsultas (p. ej. `(select auth.uid())`) y no es un CHECK
      // de tabla.
      for (final match in RegExp(
        r'CONSTRAINT\s+\w+\s+CHECK\s*\(',
        caseSensitive: false,
      ).allMatches(source)) {
        var depth = 1;
        var index = match.end;
        while (index < source.length && depth > 0) {
          final char = source[index];
          if (char == '(') depth++;
          if (char == ')') depth--;
          index++;
        }
        bodies.add(source.substring(match.end, index - 1));
      }
      return bodies;
    }

    test('ningún CHECK contiene subconsultas (PostgreSQL las rechaza)', () {
      final bodies = checkBodies(sql);
      expect(bodies, isNotEmpty);
      for (final body in bodies) {
        final upper = body.toUpperCase();
        expect(
          upper.contains('NOT EXISTS'),
          isFalse,
          reason: 'CHECK con NOT EXISTS: $body',
        );
        expect(
          upper.contains('SELECT '),
          isFalse,
          reason: 'CHECK con SELECT: $body',
        );
        expect(
          upper.contains(' FROM '),
          isFalse,
          reason: 'CHECK con FROM: $body',
        );
        expect(
          body.contains('jsonb_array_elements('),
          isFalse,
          reason: 'CHECK con set-returning function: $body',
        );
      }
    });

    test('usa una función inmutable/STRICT y los CHECK la invocan', () {
      expect(
        sql,
        contains(
          'CREATE OR REPLACE FUNCTION public.spec022_muscle_array_valid',
        ),
      );
      final start = sql.indexOf(
        'CREATE OR REPLACE FUNCTION public.spec022_muscle_array_valid',
      );
      final end = sql.indexOf(r'$$;', start);
      expect(end, greaterThan(start));
      final definition = sql.substring(start, end);
      expect(definition.toUpperCase(), contains('IMMUTABLE'));
      expect(definition.toUpperCase(), contains('STRICT'));
      expect(definition, contains('jsonb_typeof'));
      expect(definition, contains('count(DISTINCT'));
      expect(definition, contains('lower(btrim'));
      expect(
        sql,
        contains(
          'public.spec022_muscle_array_valid(secondary_muscles, target)',
        ),
      );
      expect(sql, contains('public.spec022_muscle_array_valid('));
      expect(
        sql,
        contains('REVOKE ALL ON FUNCTION public.spec022_muscle_array_valid'),
      );
      expect(
        sql,
        contains('GRANT EXECUTE ON FUNCTION public.spec022_muscle_array_valid'),
      );
    });

    // Simulación de la semántica declarada en SQL. No afirma ejecución en
    // Postgres: el entorno no tiene servidor/CLI. Cubre array, strings,
    // duplicados y equivalencia con el objetivo según docs/db.md.
    bool referenceValid(List<dynamic>? value, String? target) {
      if (value == null) return true;
      final normalizedTarget = (target ?? '').trim().toLowerCase();
      final seen = <String>{};
      for (final element in value) {
        if (element is! String) return false;
        final normalized = element.trim().toLowerCase();
        if (normalized.isEmpty || normalized == normalizedTarget) return false;
        if (!seen.add(normalized)) return false;
      }
      return true;
    }

    test('semántica: array, strings, duplicados y equivalencia objetivo', () {
      expect(referenceValid(['brachialis'], 'biceps'), isTrue);
      expect(referenceValid([], 'biceps'), isTrue);
      expect(referenceValid(null, 'biceps'), isTrue);
      expect(referenceValid(['Brachialis', 'biceps'], 'triceps'), isTrue);
      expect(referenceValid(['biceps'], 'Biceps'), isFalse);
      expect(referenceValid(['biceps', 'Biceps'], 'triceps'), isFalse);
      expect(referenceValid([1], 'biceps'), isFalse);
      expect(referenceValid([''], 'biceps'), isFalse);
      expect(referenceValid(['a', 'a'], 'b'), isFalse);
    });

    test('la migración declara explícitamente que no se ejecuta en hosted', () {
      expect(sql, contains('no se aplica'));
    });
  });
}
