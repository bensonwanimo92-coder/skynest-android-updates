import 'package:chuka/navigation/skynest_menu_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('tenant notice templates are clearly distinct from the shared reading hub', () {
    expect(tenantNoticeTemplatesMenuLabel, 'Tenant notice templates');
    expect(tenantNoticeTemplatesScreenTitle, tenantNoticeTemplatesMenuLabel);
    expect(tenantNoticeTemplatesEmptyTitle, 'No tenant notice templates yet');
    expect(tenantNoticeTemplatesEmptyDescription, contains('landlord notices'));
    expect(tenantNoticeTemplatesEmptyDescription, contains('Reading & Media Hub'));
  });
}
