import 'package:flutter_test/flutter_test.dart';
import 'package:aquagas_rider/data/models/parcel_job.dart';

void main() {
  test('reads an errand job', () {
    final j = ParcelJob.fromJson({
      'parcel_id': '7',
      'job_kind': 'errand',
      'errand': {
        'store': null,
        'budget': 500,
        'item_cost': null,
        'items': [
          {'name': 'Sugar', 'qty': 2, 'note': ''}
        ],
      },
    });
    expect(j.isErrand, isTrue);
    expect(j.errand!.budget, 500);
    expect(j.errand!.itemCost, isNull);
    expect(j.errand!.items.single.label, '2 x Sugar');
  });

  test('a parcel job has no errand details', () {
    expect(ParcelJob.fromJson({'parcel_id': '8', 'job_kind': 'parcel'}).isErrand, isFalse);
  });

  test('reads the empty cylinder flags of a gas refill errand', () {
    final j = ParcelJob.fromJson({
      'parcel_id': '9',
      'job_kind': 'errand',
      'errand': {
        'budget': 2000,
        'needs_empty': true,
        'empty_collected_at': null,
        'items': [
          {'name': '13kg gas refill', 'qty': 1}
        ],
      },
    });
    expect(j.errand!.needsEmpty, isTrue);
    expect(j.errand!.emptyCollected, isFalse);
    final done = ErrandInfo.fromJson({'budget': 1, 'needs_empty': true, 'empty_collected_at': '2026-12-23T10:00:00Z', 'items': []});
    expect(done.emptyCollected, isTrue);
  });
}
