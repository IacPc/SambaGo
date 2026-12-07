// The one route the app does not reach through `Routes`.
import 'package:flutter_test/flutter_test.dart';
import 'package:samba_go/app/router.dart';
import 'package:samba_go/features/transfers/application/foreground_service_host.dart';

void main() {
  test('the notification deep link matches the transfers route', () {
    // The foreground service's isolate cannot import the router -- doing so
    // would pull every screen in the app into the service's engine -- so it
    // carries the path as a literal. If these two ever disagree, tapping the
    // progress notification lands on the router's error page.
    expect(transfersDeepLink, Routes.transfers);
  });
}
