// lib/data/models/parcel_job.dart
//
// A parcel (point-to-point courier) job as the backend shows it to a rider
// (utils/parcelFlow.js -> serializeRiderParcel). The 4-digit hand-over code is
// never part of this payload: the rider has to ask the receiver for it.
import '../../core/utils/json_utils.dart';

class ErrandItem {
  final String name;
  final int qty;
  final String note;
  const ErrandItem({required this.name, this.qty = 1, this.note = ''});

  String get label => '$qty x $name${note.isEmpty ? '' : ' ($note)'}';
}

/// "Shop for me": the rider buys the items with their own money, up to [budget],
/// and is paid back after delivery.
class ErrandInfo {
  final String? store; // null = the rider picks the shop
  final List<ErrandItem> items;
  final double budget;
  final double? itemCost;
  /// Gas refill: the rider must take the customer's empty cylinder first.
  final bool needsEmpty;
  final bool emptyCollected;

  const ErrandInfo({
    this.store,
    required this.items,
    required this.budget,
    this.itemCost,
    this.needsEmpty = false,
    this.emptyCollected = false,
  });

  factory ErrandInfo.fromJson(Map<String, dynamic> j) => ErrandInfo(
        store: j['store']?.toString(),
        items: [
          for (final e in (j['items'] as List? ?? const []))
            if (e is Map)
              ErrandItem(
                name: (e['name'] ?? '').toString(),
                qty: asIntOr(e['qty'] ?? 1),
                note: (e['note'] ?? '').toString(),
              ),
        ],
        budget: asDoubleOr(j['budget']),
        itemCost: asDouble(j['item_cost']),
        needsEmpty: j['needs_empty'] == true,
        emptyCollected: j['empty_collected_at'] != null,
      );
}

class ParcelJob {
  /// App-wide id, e.g. "P12" (the "P" keeps it apart from order ids).
  final String id;
  final String parcelId;
  final String number;

  /// pending (offer) | accepted | in_transit | delivered | cancelled | failed
  final String status;

  /// null | en_route_pickup | arrived_pickup | en_route_dropoff | arrived_dropoff
  final String? progress;

  final String pickupAddress;
  final double? pickupLat;
  final double? pickupLng;
  final String? pickupContactName;
  final String? pickupContactPhone;
  final String? pickupNote;

  final String dropoffAddress;
  final double? dropoffLat;
  final double? dropoffLng;
  final String receiverName;
  final String receiverPhone;
  final String? dropoffNote;

  final String size;
  final String description;
  final bool fragile;
  final double distanceKm;
  final int? durationMin;

  final double total;
  final double? earning;
  final String paymentMethod;
  final String paymentStatus;

  /// Cash the rider must collect (0 when already paid / not cash).
  final double amountDue;

  /// pickup | dropoff | null
  final String? cashCollectAt;

  final DateTime? offerExpiresAt;
  final DateTime? createdAt;
  final DateTime? deliveredAt;

  /// Set only for "Shop for me" jobs.
  final ErrandInfo? errand;

  const ParcelJob({
    required this.id,
    required this.parcelId,
    required this.number,
    required this.status,
    this.progress,
    required this.pickupAddress,
    this.pickupLat,
    this.pickupLng,
    this.pickupContactName,
    this.pickupContactPhone,
    this.pickupNote,
    required this.dropoffAddress,
    this.dropoffLat,
    this.dropoffLng,
    required this.receiverName,
    required this.receiverPhone,
    this.dropoffNote,
    required this.size,
    required this.description,
    required this.fragile,
    required this.distanceKm,
    this.durationMin,
    required this.total,
    this.earning,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.amountDue,
    this.cashCollectAt,
    this.offerExpiresAt,
    this.createdAt,
    this.deliveredAt,
    this.errand,
  });

  bool get isErrand => errand != null;

  bool get isOffer => status == 'pending';
  bool get isAccepted => status == 'accepted';
  bool get isInTransit => status == 'in_transit';
  bool get isActive => isAccepted || isInTransit;
  bool get isDone => status == 'delivered' || status == 'cancelled' || status == 'failed';

  bool get cashAtPickup => amountDue > 0 && cashCollectAt == 'pickup' && isAccepted;
  bool get cashAtDropoff => amountDue > 0 && cashCollectAt == 'dropoff' && isInTransit;

  /// Seconds left to answer the offer (0 when lapsed or not an offer).
  int get offerSecondsLeft {
    final e = offerExpiresAt;
    if (!isOffer || e == null) return 0;
    final s = e.difference(DateTime.now()).inSeconds;
    return s < 0 ? 0 : s;
  }

  String get sizeLabel => size.isEmpty ? '' : '${size[0].toUpperCase()}${size.substring(1)}';

  factory ParcelJob.fromJson(Map<String, dynamic> j) {
    final pid = (j['parcel_id'] ?? j['parcelId'] ?? '').toString();
    var id = (j['id'] ?? '').toString();
    if (id.isEmpty && pid.isNotEmpty) id = 'P$pid';
    return ParcelJob(
      id: id,
      parcelId: pid.isNotEmpty ? pid : id.replaceFirst('P', ''),
      number: (j['parcel_number'] ?? j['order_number'] ?? id).toString(),
      status: (j['status'] ?? 'pending').toString(),
      progress: j['rider_progress']?.toString(),
      pickupAddress: (j['pickup_address'] ?? '').toString(),
      pickupLat: asDouble(j['pickup_latitude']),
      pickupLng: asDouble(j['pickup_longitude']),
      pickupContactName: j['pickup_contact_name']?.toString(),
      pickupContactPhone: j['pickup_contact_phone']?.toString(),
      pickupNote: j['pickup_instructions']?.toString(),
      dropoffAddress: (j['delivery_address'] ?? '').toString(),
      dropoffLat: asDouble(j['delivery_latitude']),
      dropoffLng: asDouble(j['delivery_longitude']),
      receiverName: (j['receiver_name'] ?? '').toString(),
      receiverPhone: (j['receiver_phone'] ?? '').toString(),
      dropoffNote: j['dropoff_instructions']?.toString(),
      size: (j['parcel_size'] ?? 'small').toString(),
      description: (j['parcel_description'] ?? '').toString(),
      fragile: asBool(j['is_fragile']),
      distanceKm: asDoubleOr(j['distance_km']),
      durationMin: j['duration_min'] == null ? null : asIntOr(j['duration_min']),
      total: asDoubleOr(j['total_amount']),
      earning: asDouble(j['rider_earning']),
      paymentMethod: (j['payment_method'] ?? '').toString(),
      paymentStatus: (j['payment_status'] ?? '').toString(),
      amountDue: asDoubleOr(j['amount_due']),
      cashCollectAt: j['cash_collect_at']?.toString(),
      offerExpiresAt: j['offer_expires_at'] == null ? null : DateTime.tryParse(j['offer_expires_at'].toString())?.toLocal(),
      createdAt: j['created_at'] == null ? null : DateTime.tryParse(j['created_at'].toString())?.toLocal(),
      errand: j['job_kind'] == 'errand' && j['errand'] is Map
          ? ErrandInfo.fromJson(Map<String, dynamic>.from(j['errand'] as Map))
          : null,
      deliveredAt: j['delivered_at'] == null ? null : DateTime.tryParse(j['delivered_at'].toString())?.toLocal(),
    );
  }
}

/// Reasons a rider can give when a collected parcel can't be handed over.
/// Keys must match FAIL_REASONS in the backend (utils/parcelFlow.js).
const Map<String, String> kParcelFailReasons = {
  'receiver_unreachable': 'Receiver could not be reached',
  'receiver_refused': 'Receiver refused the parcel',
  'wrong_address': 'Wrong or unreachable address',
  'no_cash': 'Receiver could not pay the cash due',
  'unsafe': 'Unsafe to complete the delivery',
  'other': 'Other (add a note)',
};
