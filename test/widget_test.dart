import 'package:flutter_test/flutter_test.dart';
import 'package:wafa_job_hub/main.dart';

void main() {
  test('bnNum converts digits', () {
    expect(bnNum(123), '১২৩');
    expect(bnNum('2026-12-31'), '২০২৬-১২-৩১');
  });

  test('circular daysLeft and expired', () {
    final c = Circular({
      'id': 'x',
      'org_bn': 'ক',
      'org_en': 'K',
      'title_bn': 'পদ',
      'title_en': 'Post',
      'posts': 5,
      'minEducation': 'SSC',
      'education_bn': 'SSC',
      'ageMax': 32,
      'start': null,
      'deadline': '2999-01-01',
      'fee_bn': '৳৫৬',
      'applyUrl': null,
      'note_bn': '',
    });
    expect(c.expired, isFalse);
    expect(c.daysLeft, greaterThan(0));
  });
}
