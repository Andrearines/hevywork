import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'media_service.dart';

const String customExerciseImageBucket = 'custom-exercise-images';

/// Gateway real de Storage. Solo se usa con Supabase configurado; los tests
/// inyectan un fake. La clave ya viene validada por el servicio de media.
class SupabaseMediaGateway implements MediaGateway {
  const SupabaseMediaGateway(this.client);

  final SupabaseClient client;

  @override
  Future<void> upload(String path, Uint8List bytes, String mimeType) async {
    await client.storage
        .from(customExerciseImageBucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: mimeType, upsert: true),
        );
  }

  @override
  Future<Uint8List?> download(String path) async {
    try {
      return await client.storage
          .from(customExerciseImageBucket)
          .download(path);
    } catch (error) {
      if (_isNotFound(error)) throw const MediaNotFoundException();
      rethrow;
    }
  }

  @override
  Future<void> remove(String path) async {
    try {
      await client.storage.from(customExerciseImageBucket).remove([path]);
    } catch (error) {
      if (_isNotFound(error)) throw const MediaNotFoundException();
      rethrow;
    }
  }

  bool _isNotFound(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('404') || text.contains('not found');
  }
}

/// Descarga paginada de snapshots completos. RLS limita las filas al propio
/// usuario; el motor pide páginas de 50 hasta cerrar cada snapshot.
typedef SupabasePageFetcher = Future<List<Map<String, dynamic>>> Function(
  String table,
  int offset,
  int limit,
);

SupabasePageFetcher supabasePageFetcher(SupabaseClient client) {
  return (String table, int offset, int limit) async {
    // Orden estable por PK (o por `date` en la clave compuesta de
    // body_metrics): sin ORDER BY, range(offset, limit) puede omitir o
    // duplicar filas entre páginas de un mismo snapshot.
    final orderColumn = table == 'body_metrics' ? 'date' : 'id';
    final rows = await client
        .from(table)
        .select()
        .order(orderColumn, ascending: true)
        .range(offset, offset + limit - 1);
    return List<Map<String, dynamic>>.from(rows);
  };
}

typedef SupabaseClaimInvoker = Future<void> Function(String localUserId);

SupabaseClaimInvoker supabaseClaimInvoker(SupabaseClient client) {
  return (String localUserId) async {
    await client.rpc(
      'claim_local_data',
      params: {'p_local_user_id': localUserId},
    );
  };
}
