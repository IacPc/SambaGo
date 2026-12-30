// QD-11: pull to refresh through the real browser screen and the real
// provider graph. The earlier tests of refresh never ran the gesture, and the
// bug lived in the gap between a provider's `await` and its own disposal.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samba_go/features/browser/application/browse_location.dart';
import 'package:samba_go/features/browser/ui/browser_screen.dart';
import 'package:samba_go/smb/fake_smb_repository.dart';

import 'harness.dart';

void main() {
  const location = BrowseLocation(profileId: 'p1', share: 'media');

  testWidgets('QD-11 pull to refresh shows a file added elsewhere', (
    tester,
  ) async {
    final smb = FakeSmbRepository()
      ..addNode('readme.txt', FakeNode.text('hello'));
    final repo = await pumpApp(
      tester,
      const BrowserScreen(location: location),
      profiles: [aProfile()],
      sessions: (_) => smb,
      surface: const Size(500, 1000),
    );
    await tester.pumpAndSettle();
    expect(find.text('readme.txt'), findsOneWidget);

    // Another client adds a file. A real profile read takes time (database,
    // keychain); that await is where the provider used to lose its ref.
    smb.addNode('added-elsewhere.txt', FakeNode.text('new'));
    repo.delay = const Duration(milliseconds: 30);

    await tester.fling(find.text('readme.txt'), const Offset(0, 500), 1000);
    await tester.pumpAndSettle();

    expect(find.text('added-elsewhere.txt'), findsOneWidget);
  });
}
