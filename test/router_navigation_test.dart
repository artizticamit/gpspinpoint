import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pinpoint/core/app_theme.dart';
import 'package:pinpoint/database/app_db.dart';
import 'package:pinpoint/navigation/app_router.dart';
import 'package:pinpoint/providers.dart';
import 'package:pinpoint/services/location_service.dart';

Position _fakePosition() => Position(
      latitude: 37.7749,
      longitude: -122.4194,
      timestamp: DateTime(2026, 1, 1),
      accuracy: 4.0,
      altitude: 15.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  testWidgets('AppRouter switches branches and opens pin details',
      (tester) async {
    final db = AppDatabase.connect(NativeDatabase.memory());
    await db.seedCategories();
    final fakeLocation = LocationService(
      permissionChecker: () async => true,
      positionStreamFactory: () => Stream.value(_fakePosition()),
      currentPositionFetcher: () async => _fakePosition(),
    );

    final router = AppRouter.createRouter();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dbProvider.overrideWithValue(db),
          locationServiceProvider.overrideWithValue(fakeLocation),
        ],
        child: MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Save a quick pin on Home
    await tester.tap(find.text('Save Location'));
    await tester.pumpAndSettle();
    expect(find.text('Pin #1'), findsOneWidget);

    // Navigate to Pins tab via NavigationBar
    await tester.tap(find.text('Pins'));
    await tester.pumpAndSettle();
    expect(find.text('Pin #1'), findsOneWidget);

    // Open PinDetailsScreen
    await tester.tap(find.text('Pin #1'));
    await tester.pumpAndSettle();
    expect(find.text('Pin Details'), findsOneWidget);

    // Back to Pins
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Navigate to Settings tab
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Appearance'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.pumpAndSettle();
    await db.close();
  });
}
