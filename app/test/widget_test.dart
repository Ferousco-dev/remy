import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remy/core/key_vault.dart';
import 'package:remy/core/replies.dart';
import 'package:remy/main.dart';
import 'package:remy/ui/overdrive_banner.dart';
import 'package:remy/ui/pressable.dart';

typedef ReplyCall = ({
  String provider,
  String key,
  String system,
  List<Turn> turns,
});

class FakeReplies implements ReplySource {
  final calls = <ReplyCall>[];
  final _pending = <Completer<String>>[];

  @override
  Future<String> reply({
    required String provider,
    required String key,
    required String system,
    required List<Turn> turns,
  }) {
    calls.add((provider: provider, key: key, system: system, turns: turns));
    _pending.add(Completer<String>());
    return _pending.last.future;
  }

  void answer(String text) => _pending.removeAt(0).complete(text);
  void fail(String message) =>
      _pending.removeAt(0).completeError(ReplyFailure(message));
}

Future<void> start(
  WidgetTester tester, {
  bool reduceMotion = false,
  ReplySource? replies,
  KeyVault? vault,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  await tester.pumpWidget(RemyApp(replies: replies, vault: vault));
  await tester.pump();
}

Finder inChip(String text) => find.descendant(
  of: find.byKey(const Key('model-chip')),
  matching: find.text(text),
);

/// From the open model sheet: taps a cloud model, which opens Settings on
/// its key row, adds a made-up key and comes back to the chat.
Future<void> connect(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(Key('model-row-$id')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(Key('key-field-$id')), 'test-key-not-real');
  await tester.pump();
  await tester.ensureVisible(find.byKey(Key('key-connect-$id')));
  await tester.tap(find.byKey(Key('key-connect-$id')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('page-back')));
  await tester.pumpAndSettle();
}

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

    await connect(tester, 'claude');
    expect(inChip('Claude'), findsOneWidget);
    await tester.tap(find.byKey(const Key('model-chip')));
    await tester.pumpAndSettle();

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
      expect(height(tester), 262);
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
      expect(height(tester), 262, reason: 'and shrinks back');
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
      expect(height(tester), 262);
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
      expect(height(tester), 262);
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

  group('Chats', () {
    double avatar(WidgetTester tester) => tester
        .getSize(
          find.descendant(
            of: find.byKey(const Key('remy-header')),
            matching: find.byType(Image),
          ),
        )
        .width;
    double avatarTop(WidgetTester tester) =>
        tester.getTopLeft(find.byKey(const Key('remy-header'))).dy;

    Future<void> say(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.byKey(const Key('send-button')));
      await tester.pumpAndSettle();
    }

    testWidgets('sending the first message moves Remy up beside his name', (
      tester,
    ) async {
      await start(tester);
      expect(avatar(tester), 96);
      final middle = avatarTop(tester);

      await tester.tap(find.byKey(const Key('send-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('bubble-0')), findsNothing);
      expect(avatar(tester), 96, reason: 'nothing to send yet');
      Pressable send() =>
          tester.widget<Pressable>(find.byKey(const Key('send-button')));
      expect(send().onTap, isNull, reason: 'off until something is typed');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(send().onTap, isNull, reason: 'spaces do not count');
      await tester.enterText(find.byType(TextField), 'x');
      await tester.pump();
      expect(send().onTap, isNotNull);

      await say(tester, 'hello Remy');
      expect(find.bySemanticsLabel('You: hello Remy'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('^Remy: I can')), findsWidgets);
      expect(find.text('Hi, I\'m Remy'), findsNothing);
      expect(avatar(tester), 32);
      expect(avatarTop(tester), lessThan(middle));
      expect(avatarTop(tester), lessThan(20));
      expect(
        find.descendant(
          of: find.byKey(const Key('remy-header')),
          matching: find.text('Remy'),
        ),
        findsOneWidget,
      );
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
    });

    testWidgets('a new chat starts clean and the old one is kept', (
      tester,
    ) async {
      await start(tester);
      await say(tester, 'first chat');
      await tester.tap(find.byKey(const Key('new-chat-button')));
      await tester.pumpAndSettle();
      expect(find.text('Hi, I\'m Remy'), findsOneWidget);
      expect(avatar(tester), 96);
      expect(find.bySemanticsLabel('You: first chat'), findsNothing);
      await say(tester, 'second chat');

      await tester.tap(find.byKey(const Key('chats-button')));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsOneWidget);
      expect(find.text('first chat'), findsOneWidget);
      expect(find.text('second chat'), findsOneWidget);
      await tester.tap(find.text('first chat'));
      await tester.pumpAndSettle();
      expect(find.text('Chats'), findsNothing);
      expect(find.bySemanticsLabel('You: first chat'), findsWidgets);
      expect(find.bySemanticsLabel('You: second chat'), findsNothing);
    });

    testWidgets('tapping Remy opens his profile, and back returns', (
      tester,
    ) async {
      await start(tester);
      await say(tester, 'hi');
      await tester.tap(find.byKey(const Key('remy-header')));
      await tester.pumpAndSettle();
      expect(find.text('Your assistant. Lives on this phone.'), findsOneWidget);
      expect(find.text('On this phone'), findsOneWidget);
      expect(find.text('3 on'), findsOneWidget);
      expect(find.text('No automations yet'), findsOneWidget);
      expect(
        DefaultTextStyle.of(
          tester.element(find.text('No automations yet')),
        ).style.decoration,
        isNot(TextDecoration.underline),
        reason: 'pages outside the chat screen must set their own text style',
      );
      await tester.tap(find.byKey(const Key('page-back')));
      await tester.pumpAndSettle();
      expect(find.text('No automations yet'), findsNothing);
      expect(find.bySemanticsLabel('You: hi'), findsWidgets);
    });

    testWidgets('with reduced motion and large text it still works', (
      tester,
    ) async {
      await start(tester, reduceMotion: true);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();
      await say(tester, 'a long message that should wrap onto several lines');
      expect(avatar(tester), 32);
      await tester.tap(find.byKey(const Key('remy-header')));
      await tester.pumpAndSettle();
      expect(find.text('Your assistant. Lives on this phone.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Settings', () {
    Future<void> openModels(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
    }

    Future<void> openSettings(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('remy-header')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('profile-settings')));
      await tester.tap(find.byKey(const Key('profile-settings')));
      await tester.pumpAndSettle();
    }

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('page-back')));
      await tester.pumpAndSettle();
    }

    double voice(WidgetTester tester) =>
        tester.widget<Opacity>(find.byKey(const Key('voice-button'))).opacity;

    testWidgets('the model sheet never asks for a key, Settings does', (
      tester,
    ) async {
      await start(tester);
      await openModels(tester);
      expect(find.text('Not connected'), findsNWidgets(3));
      await tester.tap(find.byKey(const Key('model-row-claude')));
      await tester.pumpAndSettle();
      expect(find.text('Settings'), findsOneWidget);
      expect(
        find.byKey(const Key('models-header')).hitTestable(),
        findsNothing,
      );

      final field = tester.widget<TextField>(
        find.byKey(const Key('key-field-claude')),
      );
      expect(field.obscureText, isTrue, reason: 'the key is hidden as typed');
      expect(field.autocorrect, isFalse);
      expect(field.enableSuggestions, isFalse);
      Pressable button() => tester.widget<Pressable>(
        find.descendant(
          of: find.byKey(const Key('key-connect-claude')),
          matching: find.byType(Pressable),
        ),
      );
      expect(button().onTap, isNull, reason: 'no key, no connect');
      await tester.enterText(find.byKey(const Key('key-field-claude')), '  ');
      await tester.pump();
      expect(button().onTap, isNull);

      await tester.enterText(
        find.byKey(const Key('key-field-claude')),
        'test-key-not-real',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('key-connect-claude')));
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsOneWidget);
      expect(find.byKey(const Key('key-field-claude')), findsNothing);
      expect(find.text('test-key-not-real'), findsNothing);
      await back(tester);
      expect(inChip('Claude'), findsOneWidget, reason: 'picked once connected');

      // Removing the key sends the chat back to the phone model.
      await openModels(tester);
      await tester.tap(find.byKey(const Key('model-row-local')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('model-row-claude')));
      await tester.pumpAndSettle();
      expect(inChip('Claude'), findsOneWidget, reason: 'one tap now');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('new-chat-button')));
      await tester.pumpAndSettle();
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('settings-model-claude')));
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsNothing);
      await back(tester);
      expect(find.text('On this phone'), findsWidgets, reason: 'profile row');
      await back(tester);
      expect(inChip('On this phone'), findsOneWidget);
    });

    testWidgets('one key row at a time, and a half-typed key is dropped', (
      tester,
    ) async {
      await start(tester);
      await openSettings(tester);
      await tester.tap(find.byKey(const Key('settings-model-claude')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('key-field-claude')),
        'half-typed',
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings-model-gemini')),
      );
      await tester.tap(find.byKey(const Key('settings-model-gemini')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-field-claude')), findsNothing);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('key-field-gemini')))
            .controller!
            .text,
        isEmpty,
        reason: 'the other row does not inherit the text',
      );
      await tester.enterText(
        find.byKey(const Key('key-field-gemini')),
        'half-typed',
      );
      await back(tester);
      await tester.ensureVisible(find.byKey(const Key('profile-settings')));
      await tester.tap(find.byKey(const Key('profile-settings')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('key-field-gemini')), findsNothing);
      expect(find.text('Connected'), findsNothing);
      await back(tester);
      await back(tester);
      expect(inChip('On this phone'), findsOneWidget, reason: 'not picked');
    });

    testWidgets('your name, the persona and imported memory are kept', (
      tester,
    ) async {
      await start(tester);
      await openSettings(tester);
      await tester.enterText(find.byKey(const Key('settings-name')), ' Ada ');
      await tester.pump();

      expect(find.text('Default'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('settings-memory')));
      expect(find.text('Empty'), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-memory')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit-field')),
        'Likes short answers.',
      );
      await tester.tap(find.byKey(const Key('edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('3 words'), findsOneWidget);

      // Leaving without Save changes nothing.
      await tester.tap(find.byKey(const Key('settings-memory')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('edit-field')), 'x');
      await back(tester);
      expect(find.text('3 words'), findsOneWidget);

      await tester.tap(find.byKey(const Key('settings-persona')));
      await tester.pumpAndSettle();
      expect(find.textContaining('You are Remy'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('edit-field')), 'Be brief.');
      await tester.tap(find.byKey(const Key('edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('Edited'), findsOneWidget);
      await tester.tap(find.byKey(const Key('settings-persona')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit-clear')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('edit-save')));
      await tester.pumpAndSettle();
      expect(find.text('Default'), findsOneWidget);

      await back(tester);
      await back(tester);
      expect(find.text("Hi Ada, I'm Remy"), findsOneWidget);
    });

    testWidgets('pictures and voice wake up only with a cloud model', (
      tester,
    ) async {
      await start(tester);
      Pressable tile() => tester.widget<Pressable>(
        find.descendant(
          of: find.byKey(const Key('attach-photos')),
          matching: find.byType(Pressable),
        ),
      );
      expect(voice(tester), lessThan(1));
      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      expect(tile().onTap, isNull);
      await tester.tap(find.byKey(const Key('attach-close')));
      await tester.pumpAndSettle();

      await openModels(tester);
      await connect(tester, 'openai');
      expect(voice(tester), 1);
      await tester.tap(find.byKey(const Key('attach-button')));
      await tester.pumpAndSettle();
      expect(tile().onTap, isNotNull);
      await tester.tap(find.byKey(const Key('attach-close')));
      await tester.pumpAndSettle();

      await openModels(tester);
      await tester.tap(find.byKey(const Key('model-row-local')));
      await tester.pumpAndSettle();
      expect(voice(tester), lessThan(1));
    });
  });

  group('Real replies', () {
    Future<FakeReplies> onClaude(WidgetTester tester) async {
      final replies = FakeReplies();
      final vault = MemoryKeyVault();
      await vault.save('claude', 'k-test-not-real');
      await start(tester, replies: replies, vault: vault);
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
      expect(find.text('Connected'), findsOneWidget, reason: 'key was kept');
      await tester.tap(find.byKey(const Key('model-row-claude')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(inChip('Claude'), findsOneWidget);
      return replies;
    }

    Future<void> say(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.byKey(const Key('send-button')));
      await tester.pump();
      await tester.pump();
    }

    Pressable send(WidgetTester tester) =>
        tester.widget<Pressable>(find.byKey(const Key('send-button')));

    testWidgets('a cloud chat goes to the model with the key and the prompt', (
      tester,
    ) async {
      final replies = await onClaude(tester);
      await say(tester, 'hello');
      expect(find.byKey(const Key('bubble-waiting')), findsOneWidget);
      expect(find.textContaining("I can't answer yet"), findsNothing);
      final call = replies.calls.single;
      expect(call.provider, 'claude');
      expect(call.key, 'k-test-not-real');
      expect(call.system, contains('You are Remy'));
      expect(call.turns.map((t) => (t.fromUser, t.text)), [(true, 'hello')]);
      expect(find.text('k-test-not-real'), findsNothing);

      // No second message while the first is still out.
      await tester.enterText(find.byType(TextField), 'again');
      await tester.pump();
      expect(send(tester).onTap, isNull);
      await tester.enterText(find.byType(TextField), '');

      // The reply lands in the chat it was asked in, even after moving on.
      await tester.tap(find.byKey(const Key('new-chat-button')));
      await tester.pumpAndSettle();
      replies.answer('Hello back.');
      await tester.pumpAndSettle();
      expect(find.text('Hello back.'), findsNothing);
      expect(find.text('Hi, I\'m Remy'), findsOneWidget);
      await tester.tap(find.byKey(const Key('chats-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('hello'));
      await tester.pumpAndSettle();
      expect(find.text('Hello back.'), findsOneWidget);
      expect(find.byKey(const Key('bubble-waiting')), findsNothing);

      await say(tester, 'and you?');
      expect(replies.calls.last.turns.map((t) => t.text), [
        'hello',
        'Hello back.',
        'and you?',
      ]);
      replies.answer('Fine.');
      await tester.pumpAndSettle();
    });

    testWidgets('a failure is shown plainly and never sent back to the model', (
      tester,
    ) async {
      final replies = await onClaude(tester);
      await say(tester, 'hello');
      replies.fail('Claude did not accept that key. Check it in Settings.');
      await tester.pumpAndSettle();
      expect(
        find.text('Claude did not accept that key. Check it in Settings.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('bubble-waiting')), findsNothing);
      await say(tester, 'retry');
      expect(replies.calls.last.turns.map((t) => t.text), ['hello', 'retry']);
      replies.answer('ok');
      await tester.pumpAndSettle();
    });

    testWidgets('with no core to run, a cloud chat says so', (tester) async {
      final vault = MemoryKeyVault();
      await vault.save('claude', 'k-test-not-real');
      await start(tester, vault: vault);
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('model-row-claude')));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await say(tester, 'hello');
      await tester.pumpAndSettle();
      expect(
        find.text('Claude only works in the app, not in this preview.'),
        findsOneWidget,
      );
    });

    testWidgets('keys go to the vault, and removing one deletes it', (
      tester,
    ) async {
      final vault = MemoryKeyVault();
      await start(tester, replies: FakeReplies(), vault: vault);
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
      await connect(tester, 'claude');
      expect(await vault.read('claude'), 'test-key-not-real');
      expect(await vault.has('gemini'), isFalse);

      await tester.tap(find.byKey(const Key('remy-header')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('profile-settings')));
      await tester.tap(find.byKey(const Key('profile-settings')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings-model-claude')));
      await tester.pumpAndSettle();
      expect(await vault.has('claude'), isFalse);
    });

    testWidgets('a device with no secure store refuses to keep a key', (
      tester,
    ) async {
      const channel = MethodChannel('remy/keys');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async => throw PlatformException(code: 'failed'),
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await start(tester, vault: const DeviceKeyVault());
      await tester.tap(find.byKey(const Key('model-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('model-row-claude')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('key-field-claude')),
        'test-key-not-real',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('key-connect-claude')));
      await tester.pumpAndSettle();
      expect(
        find.text('Keys cannot be kept safely on this device yet.'),
        findsOneWidget,
      );
      expect(find.text('Connected'), findsNothing);
      expect(find.text('test-key-not-real'), findsNothing);
    });
  });
}
