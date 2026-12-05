import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pinpoint/core/app_theme.dart';
import 'package:pinpoint/database/app_db.dart';
import 'package:pinpoint/features/home/home_screen.dart';
import 'package:pinpoint/features/pins/pin_details_screen.dart';
import 'package:pinpoint/features/pins/pins_list_screen.dart';
import 'package:pinpoint/features/settings/settings_screen.dart';
import 'package:pinpoint/models/pin.dart';
import 'package:pinpoint/providers.dart';
import 'package:pinpoint/repositories/pin_repository.dart';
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

  late AppDatabase db;
  late PinRepository repo;
  late LocationService fakeLocation;

  setUp(() async {
    db = AppDatabase.connect(NativeDatabase.memory());
    await db.seedCategories();
    repo = PinRepository(db);
    fakeLocation = LocationService(
      permissionChecker: () async => true,
      positionStreamFactory: () => Stream.value(_fakePosition()),
      currentPositionFetcher: () async => _fakePosition(),
    );
  });

  tearDown(() async {
    await db.close();
  });

  Widget wrapWithApp(Widget child) {
    return ProviderScope(
      overrides: [
        dbProvider.overrideWithValue(db),
        locationServiceProvider.overrideWithValue(fakeLocation),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: child,
      ),
    );
  }

  Future<void> disposeTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(Duration.zero);
    await tester.pumpAndSettle();
  }

  testWidgets('HomeScreen saves quick pin and updates recent list',
      (tester) async {
    await tester.pumpWidget(wrapWithApp(const HomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('PinPoint'), findsOneWidget);
    expect(find.text('Save Location'), findsOneWidget);
    expect(find.text('No pins saved yet'), findsOneWidget);

    await tester.tap(find.text('Save Location'));
    await tester.pumpAndSettle();

    expect(find.textContaining('saved'), findsWidgets);
    expect(find.text('Pin #1'), findsOneWidget);
    expect(find.text('Excellent (±4m)'), findsOneWidget);

    await disposeTree(tester);
  });

  testWidgets('PinsListScreen searches and filters active/archived pins',
      (tester) async {
    final now = DateTime(2026, 5, 1);
    await repo.addPin(
      Pin(
        latitude: 37.77,
        longitude: -122.41,
        accuracy: 5.0,
        title: 'Golden Gate Overlook',
        description: 'Windy viewpoint',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repo.addPin(
      Pin(
        latitude: 37.80,
        longitude: -122.45,
        accuracy: 8.0,
        title: 'Old Pier',
        isArchived: true,
        createdAt: now,
        updatedAt: now,
      ),
    );

    await tester.pumpWidget(wrapWithApp(const PinsListScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Golden Gate Overlook'), findsOneWidget);
    expect(find.text('Old Pier'), findsNothing);

    await tester.enterText(find.byType(TextField), 'nope');
    await tester.pumpAndSettle();
    expect(find.text('No matching pins found.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Archived'));
    await tester.pumpAndSettle();
    expect(find.text('Old Pier'), findsOneWidget);
    expect(find.text('Golden Gate Overlook'), findsNothing);

    await disposeTree(tester);
  });

  testWidgets('PinDetailsScreen renders metadata and photo section',
      (tester) async {
    final now = DateTime(2026, 5, 2, 10, 30);
    final id = await repo.addPin(
      Pin(
        latitude: 37.7749,
        longitude: -122.4194,
        altitude: 22.5,
        accuracy: 3.5,
        title: 'Basecamp',
        description: 'Meeting point',
        createdAt: now,
        updatedAt: now,
      ),
    );

    await tester.pumpWidget(wrapWithApp(PinDetailsScreen(pinId: id)));
    await tester.pumpAndSettle();

    expect(find.text('Basecamp'), findsOneWidget);
    expect(find.text('Meeting point'), findsOneWidget);
    expect(find.text('22.5 m'), findsOneWidget);
    expect(find.text('Photos (0)'), findsOneWidget);

    await disposeTree(tester);
  });

  testWidgets('SettingsScreen updates theme mode and creates collection',
      (tester) async {
    await tester.pumpWidget(wrapWithApp(const SettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('No collections yet'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No collections yet'), findsOneWidget);

    final addButtons = find.text('Add');
    await tester.tap(addButtons.last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Collection Name'),
      'Weekend Hikes',
    );
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();

    expect(find.text('Weekend Hikes'), findsOneWidget);

    await disposeTree(tester);
  });
}
