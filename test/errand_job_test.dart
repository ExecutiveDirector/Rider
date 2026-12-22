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
}
