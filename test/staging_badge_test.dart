import 'package:discipline_mind/common/staging_badge.dart';
import 'package:discipline_mind/services/api/api_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Only the staging API counts as staging', () {
    bool staging(String url) => ApiConfig.isStagingUrl(url);
    expect(staging('https://staging-api.disciplinedminds.in/api/'), isTrue);
    expect(staging('https://api.disciplinedminds.in/api/'), isFalse);
    expect(staging('https://v2-api.disciplinedminds.in/api/'), isFalse);
    expect(staging('https://api.disciplinedminds.in/staging/'), isFalse);
  });

  for (final visible in [true, false]) {
    testWidgets('Badge visible: $visible, page still works', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          builder: (_, child) => StagingBadge(visible: visible, child: child!),
          home: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => taps++,
          ),
        ),
      );
      final badge = find.text('STAGING');
      expect(badge, visible ? findsOneWidget : findsNothing);
      await tester.tapAt(
        visible ? tester.getCenter(badge) : const Offset(400, 10),
      );
      expect(taps, 1);
    });
  }
}
