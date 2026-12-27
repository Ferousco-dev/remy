import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remy/main.dart';
import 'package:remy/ui/overdrive_banner.dart';

Future<void> start(WidgetTester tester, {bool reduceMotion = false}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(const RemyApp());
}

Finder inChip(String text) => find.descendant(
  of: find.byKey(const Key('model-chip')),
  matching: find.text(text),
);

double sheetTop(WidgetTester tester) =>
    tester.getTopLeft(find.byKey(const Key('sheet'))).dy;

void main() {
  testWidgets('the chat screen starts with the sheet closed', (tester) async {
    await start(tester);
    expect(find.text('Hi, I\'m Remy'), findsOneWidget);
    expect(find.text('Ask Remy anything'), findsOneWidget);
    expect(inChip('On this phone'), findsOneWidget);
    expect(find.byKey(const Key('sheet')), findsNothing);
  });

  testWidgets('picking a model and an effort level changes what is shown', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('model-chip')));
    await tester.pumpAndSettle();
    expect(find.text('Select model'), findsOneWidget);

    await tester.tap(find.byKey(const Key('model-claude')));
    await tester.pumpAndSettle();
    expect(inChip('Claude'), findsOneWidget);

    await tester.tap(find.byKey(const Key('effort-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('effort-max')));
    await tester.pumpAndSettle();
    final row = tester.getRect(find.byKey(const Key('effort-max')));
    final tick = tester.getRect(
      find
          .descendant(
            of: find.byKey(const Key('effort-max')),
            matching: find.byType(CustomPaint),
          )
          .last,
    );
    expect(
      row.right - tick.right,
      16,
      reason: 'the tick sits at the right edge of its row',
    );
    await tester.tap(find.byKey(const Key('back-button')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('effort-row')),
        matching: find.text('Max'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('close-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sheet')), findsNothing);
  });

  testWidgets('sliding off a row before letting go changes nothing', (
    tester,
  ) async {
    await start(tester);
    await tester.tap(find.byKey(const Key('model-chip')));
    await tester.pumpAndSettle();
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('model-gemini'))),
    );
    await tester.pump();
    await gesture.moveBy(const Offset(0, 90));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(inChip('On this phone'), findsOneWidget);
  });

  testWidgets(
    'the sheet closes on a long drag, the scrim and the back button',
    (tester) async {
      await start(tester);
      final chip = find.byKey(const Key('model-chip'));

      await tester.tap(chip);
      await tester.pumpAndSettle();
      final open = sheetTop(tester);
      await tester.drag(
        find.byKey(const Key('models-header')),
        const Offset(0, 60),
      );
      await tester.pumpAndSettle();
      expect(sheetTop(tester), open, reason: 'a short drag springs back');

      await tester.drag(
        find.byKey(const Key('models-header')),
        const Offset(0, 260),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sheet')), findsNothing);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 120));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sheet')), findsNothing);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('effort-row')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        find.text('Select model'),
        findsOneWidget,
        reason: 'back leaves the effort page first',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sheet')), findsNothing);
    },
  );

  testWidgets('with reduced motion the sheet fades in place and never slides', (
    tester,
  ) async {
    await start(tester, reduceMotion: true);
    await tester.tap(find.byKey(const Key('model-chip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final early = sheetTop(tester);
    await tester.pumpAndSettle();
    expect(sheetTop(tester), early);
    await tester.tap(find.byKey(const Key('effort-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effort-high')), findsOneWidget);
  });

  testWidgets('long names and large text do not overflow', (tester) async {
    await start(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('model-chip')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('effort-row')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('effort-row')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('effort-high')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Overdrive banner', () {
    OverdriveBannerState banner(WidgetTester tester) =>
        tester.state(find.byKey(const Key('overdrive-banner')));
    Color labelColor(WidgetTester tester) => DefaultTextStyle.of(
      tester.element(
        find.descendant(
          of: find.byKey(const Key('effort-overdrive')),
          matching: find.text('Overdrive'),
        ),
      ),
    ).style.color!;

    Future<void> openEffort(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('effort-row')));
      await tester.pumpAndSettle();
    }

    testWidgets(
      'picking Overdrive plays it in, and another level plays it out and stops the loop',
      (tester) async {
        await start(tester);
        await openEffort(tester);
        expect(banner(tester).phase, BannerPhase.off);
        expect(banner(tester).isLooping, isFalse);
        final plain = labelColor(tester);

        await tester.tap(find.byKey(const Key('effort-overdrive')));
        await tester.pump();
        expect(banner(tester).phase, BannerPhase.entering);
        await tester.pump(const Duration(milliseconds: 16));
        await tester.pump(const Duration(milliseconds: 300));
        expect(banner(tester).phase, BannerPhase.on);
        expect(banner(tester).isLooping, isTrue);
        expect(labelColor(tester), isNot(plain));
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        expect(
          banner(tester).clockMs,
          greaterThan(1500),
          reason: 'the show keeps running',
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('effort-low')));
        await tester.pump();
        expect(banner(tester).phase, BannerPhase.leaving);
        // Only settles if the frame loop really stops.
        await tester.pumpAndSettle();
        expect(banner(tester).phase, BannerPhase.off);
        expect(banner(tester).isLooping, isFalse);
        expect(labelColor(tester), plain);
      },
    );

    testWidgets(
      'coming back to the page shows it already playing, and leaving stops it',
      (tester) async {
        await start(tester);
        await openEffort(tester);
        await tester.tap(find.byKey(const Key('effort-overdrive')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.byKey(const Key('back-button')));
        await tester.pumpAndSettle();
        expect(find.text('Select model'), findsOneWidget);

        await tester.tap(find.byKey(const Key('effort-row')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
        expect(
          banner(tester).phase,
          BannerPhase.on,
          reason: 'no entry animation on the way back',
        );
        expect(banner(tester).clockMs, greaterThanOrEqualTo(650));
        await tester.pump(const Duration(milliseconds: 400));

        await tester.tapAt(const Offset(195, 120));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sheet')), findsNothing);
      },
    );

    testWidgets('with reduced motion it is one still frame and no loop', (
      tester,
    ) async {
      await start(tester, reduceMotion: true);
      await openEffort(tester);
      await tester.tap(find.byKey(const Key('effort-overdrive')));
      await tester.pumpAndSettle();
      expect(banner(tester).phase, BannerPhase.on);
      expect(banner(tester).isLooping, isFalse);
      await tester.tap(find.byKey(const Key('effort-high')));
      await tester.pumpAndSettle();
      expect(banner(tester).phase, BannerPhase.off);
    });
  });

  group('The + sheet', () {
    Finder inRow(String text) => find.descendant(
      of: find.byKey(const Key('connectors-row')),
      matching: find.text(text),
    );
    double height(WidgetTester tester) =>
        tester.getSize(find.byKey(const Key('attach-sheet'))).height;

    Future<void> openConnectors(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('connectors-row')));
      await tester.pumpAndSettle();
    }

    testWidgets('the + button opens Add to chat, and it closes again', (
      tester,
    ) async {
      await start(tester);
      expect(find.byKey(const Key('attach-sheet')), findsNothing);
      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      expect(find.text('Add to chat'), findsOneWidget);
      for (final label in ['Camera', 'Photos', 'Files']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(inRow('3 on'), findsOneWidget);
      expect(height(tester), 236);
      expect(
        find.byKey(const Key('sheet')),
        findsNothing,
        reason: 'the model sheet stays shut',
      );

      await tester.tap(find.byKey(const Key('attach-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attach-sheet')), findsNothing);

      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(195, 120));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attach-sheet')), findsNothing);
    });

    testWidgets('switching connectors changes the count on the first page', (
      tester,
    ) async {
      await start(tester);
      await openConnectors(tester);
      expect(find.text('Connectors'), findsWidgets);
      expect(height(tester), 445, reason: 'the sheet grows for the list');
      expect(find.bySemanticsLabel('Drive, off'), findsOneWidget);

      await tester.tap(find.byKey(const Key('connector-drive')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Drive, on'), findsOneWidget);
      await tester.tap(find.byKey(const Key('connector-gmail')));
      await tester.tap(find.byKey(const Key('connector-calendar')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Gmail, off'), findsOneWidget);

      await tester.tap(find.byKey(const Key('connectors-back')));
      await tester.pumpAndSettle();
      expect(inRow('2 on'), findsOneWidget);
      expect(height(tester), 236, reason: 'and shrinks back');
    });

    testWidgets('sliding off a connector before letting go changes nothing', (
      tester,
    ) async {
      await start(tester);
      await openConnectors(tester);
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const Key('connector-notion'))),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveBy(const Offset(0, 160));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Notion, off'), findsOneWidget);
    });

    testWidgets('back leaves Connectors first, and it reopens on Add to chat', (
      tester,
    ) async {
      await start(tester);
      await openConnectors(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attach-sheet')), findsOneWidget);
      expect(height(tester), 236);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attach-sheet')), findsNothing);

      await openConnectors(tester);
      await tester.drag(
        find.byKey(const Key('connectors-header')),
        const Offset(0, 300),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('attach-sheet')), findsNothing);
      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      expect(height(tester), 236);
      expect(inRow('3 on'), findsOneWidget);
    });

    testWidgets('large text and reduced motion do not break either page', (
      tester,
    ) async {
      await start(tester, reduceMotion: true);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      await openConnectors(tester);
      expect(height(tester), 445);
      await tester.ensureVisible(find.byKey(const Key('connector-github')));
      await tester.tap(find.byKey(const Key('connector-github')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('GitHub, off'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
