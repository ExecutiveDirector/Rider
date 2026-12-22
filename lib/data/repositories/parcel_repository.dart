// lib/data/repositories/parcel_repository.dart
import 'package:dio/dio.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/api_service.dart';
import '../models/parcel_job.dart';

class ParcelRepository {
  final _api = ApiService.instance;

  String _path(String parcelId, [String? verb]) =>
      '${ApiConstants.parcelsBase}/$parcelId${verb == null ? '' : '/$verb'}';

  /// "P12" -> "12" (the API takes the bare numeric id).
  static String bare(String id) => id.startsWith('P') ? id.substring(1) : id;

  ParcelJob _one(dynamic body) {
    final m = body is Map ? body : const {};
    final d = m['data'] ?? m['parcel'] ?? m;
    return ParcelJob.fromJson(Map<String, dynamic>.from(d as Map));
  }

  Future<List<ParcelJob>> getActive() async {
    final res = await _api.get(ApiConstants.parcelsActive);
    final List data = (res.data is Map ? res.data['parcels'] : res.data) ?? [];
    return data.map((e) => ParcelJob.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<List<ParcelJob>> getCompleted({int page = 1}) async {
    final res = await _api.get(ApiConstants.parcelsCompleted, params: {'page': page, 'limit': 20});
    final List data = (res.data is Map ? res.data['parcels'] : res.data) ?? [];
    return data.map((e) => ParcelJob.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }

  Future<ParcelJob> getById(String id) async => _one((await _api.get(_path(bare(id)))).data);

  Future<ParcelJob> accept(String id) async => _one((await _api.post(_path(bare(id), 'accept'))).data);

  Future<void> decline(String id, {String? reason}) =>
      _api.post(_path(bare(id), 'decline'), data: {'reason': reason ?? 'Rider unavailable'});

  Future<void> release(String id, String reason) =>
      _api.post(_path(bare(id), 'release'), data: {'reason': reason});

  /// en_route_pickup | arrived_pickup | en_route_dropoff | arrived_dropoff
  Future<ParcelJob> progress(String id, String step) async =>
      _one((await _api.post(_path(bare(id), 'progress'), data: {'step': step})).data);

  /// [cashCollected] is required when the sender pays cash at pickup.
  /// [photoPath] is an optional photo taken at pickup (the receipt for errands) (sent as multipart).
  Future<ParcelJob> pickup(String id, {double? cashCollected, double? itemCost, String? photoPath}) async {
    final fields = <String, dynamic>{
      if (cashCollected != null) 'cash_collected': cashCollected,
      if (itemCost != null) 'item_cost': itemCost, // errands: the receipt total
    };
    final dynamic body = photoPath == null
        ? fields
        : FormData.fromMap({
            ...fields,
            'proof_photo': await MultipartFile.fromFile(photoPath, filename: 'parcel_pickup_${bare(id)}.jpg'),
          });
    return _one((await _api.post(_path(bare(id), 'pickup'), data: body)).data);
  }

  /// [code] is the receiver's 4-digit code. [cashCollected] is required when the receiver pays.
  Future<ParcelJob> deliver(
    String id, {
    required String code,
    double? cashCollected,
    String? note,
    double? lat,
    double? lng,
    String? photoPath, // optional photo of the parcel at hand-over
  }) async {
    final fields = <String, dynamic>{
      'code': code,
      if (cashCollected != null) 'cash_collected': cashCollected,
      if (note != null && note.isNotEmpty) 'note': note,
      if (lat != null) 'latitude': lat,
      if (lng != null) 'longitude': lng,
    };
    final dynamic body = photoPath == null
        ? fields
        : FormData.fromMap({
            ...fields,
            'proof_photo': await MultipartFile.fromFile(photoPath, filename: 'parcel_delivery_${bare(id)}.jpg'),
          });
    return _one((await _api.post(_path(bare(id), 'deliver'), data: body)).data);
  }

  Future<void> fail(String id, {required String reasonCode, String? note}) =>
      _api.post(_path(bare(id), 'fail'), data: {
        'reason_code': reasonCode,
        if (note != null && note.isNotEmpty) 'note': note,
      });
}
