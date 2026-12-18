import '../../../core/errors/app_exception.dart';
import '../../../core/services/supabase_service.dart';

class SecretaryRepository {
  const SecretaryRepository();

  Future<Map<String, dynamic>> fetchDashboardStats(String societyId) async {
    try {
      final res = await SupabaseService.client.rpc(
        'get_secretary_dashboard_stats',
        params: {'p_society_id': societyId},
      );
      return Map<String, dynamic>.from(res as Map<dynamic, dynamic>);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<List<Map<String, dynamic>>> fetchFlats(String societyId) async {
    final res = await SupabaseService.client
        .from('flats')
        .select('*, buildings(name, code), wings(name, code)')
        .eq('society_id', societyId)
        .isFilter('deleted_at', null)
        .order('flat_number');
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<List<Map<String, dynamic>>> fetchSocietyMembers(String societyId) async {
    final res = await SupabaseService.client
        .from('user_roles')
        .select('id, role, is_active, granted_at, users(id, full_name, email, phone, avatar_url, is_active)')
        .eq('society_id', societyId)
        .order('granted_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }

  Future<void> addBuilding({
    required String societyId,
    required String name,
    required String code,
    required int totalFloors,
  }) async {
    try {
      await SupabaseService.client.from('buildings').insert({
        'society_id': societyId,
        'name': name,
        'code': code,
        'total_floors': totalFloors,
      });
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> addFlat({
    required String societyId,
    required String buildingId,
    required String flatNumber,
    required int floorNumber,
    required String bhkType,
    double? carpetAreaSqft,
  }) async {
    try {
      await SupabaseService.client.from('flats').insert({
        'society_id': societyId,
        'building_id': buildingId,
        'flat_number': flatNumber,
        'floor_number': floorNumber,
        'bhk_type': bhkType,
        'carpet_area_sqft': carpetAreaSqft,
      });
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> toggleUserRoleActive({
    required String userRoleId,
    required bool isActive,
  }) async {
    try {
      await SupabaseService.client
          .from('user_roles')
          .update({'is_active': isActive})
          .eq('id', userRoleId);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<Map<String, dynamic>> runBulkImport({
    required String societyId,
    required String entityType,
    required String fileName,
    required String fileFormat,
    required Map<String, String> columnMapping,
    required List<Map<String, dynamic>> rows,
    required bool dryRun,
  }) async {
    try {
      final response = await SupabaseService.client.functions.invoke(
        'bulk-import',
        body: {
          'society_id': societyId,
          'entity_type': entityType,
          'file_name': fileName,
          'file_format': fileFormat,
          'column_mapping': columnMapping,
          'rows': rows,
          'dry_run': dryRun,
        },
      );
      if (response.status != 200) {
        throw AppException(response.data?['error']?.toString() ?? 'Bulk import error');
      }
      return Map<String, dynamic>.from(response.data as Map<dynamic, dynamic>);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<List<Map<String, dynamic>>> fetchImportHistory(String societyId) async {
    final res = await SupabaseService.client
        .from('import_jobs')
        .select('*')
        .eq('society_id', societyId)
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(res as List<dynamic>);
  }
}
