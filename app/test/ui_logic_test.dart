import 'package:flutter_test/flutter_test.dart';
import 'package:remy/ui/brand_marks.dart';
import 'package:remy/ui/chats.dart';
import 'package:remy/ui/choices.dart';
import 'package:remy/ui/icons.dart';
import 'package:remy/ui/overdrive_art.dart';
import 'package:remy/ui/persona.dart';
import 'package:remy/ui/settings.dart';

void main() {
  test('the sheet closes on a long drag or a quick flick, not on a nudge', () {
    SheetRelease after(double dragged, double velocity) =>
        decideSheetRelease(dragged: dragged, velocity: velocity, height: 445);
    expect(after(134, 0), SheetRelease.dismiss);
    expect(after(133, 0), SheetRelease.restore);
    expect(after(30, 900), SheetRelease.dismiss);
    expect(
      after(20, 900),
      SheetRelease.restore,
      reason: 'a flick needs some distance',
    );
    expect(after(30, 700), SheetRelease.restore);
    expect(
      after(-40, 2000),
      SheetRelease.restore,
      reason: 'dragging up never closes',
    );
  });

  test('every icon shape reads and fits its 24 px box', () {
    for (final icon in RemyIcons.all) {
      for (final data in icon.paths) {
        final box = parseIconPath(data).getBounds();
        expect(box.isEmpty && box.longestSide == 0, isFalse, reason: data);
        expect(
          box.left >= 0 && box.top >= 0 && box.right <= 24 && box.bottom <= 24,
          isTrue,
          reason: data,
        );
      }
    }
    expect(() => parseIconPath('M1 1Q2 2 3 3'), throwsFormatException);
    expect(() => parseIconPath('M1 1L2'), throwsFormatException);
  });

  test('the default effort is one of the levels on offer', () {
    expect(Effort.values, contains(Effort.standard));
    expect(modelChoices.map((m) => m.id).toSet().length, modelChoices.length);
  });

  test('every mascot frame is a full 15 by 12 picture in known colours', () {
    expect(mascotFrames.keys, MascotFrame.values);
    for (final frame in mascotFrames.values) {
      expect(frame.length, spriteH);
      for (final line in frame) {
        expect(line.length, spriteW);
        expect(
          line.split('').every((c) => c == '.' || palette.containsKey(c)),
          isTrue,
          reason: line,
        );
      }
    }
    expect(
      mascotFrames[MascotFrame.idleA]!.join().contains('G'),
      isFalse,
      reason: 'no guitar before the pull',
    );
    expect(mascotFrames[MascotFrame.hold]!.join().contains('G'), isTrue);
    expect(
      mascotFrames[MascotFrame.idleA],
      isNot(mascotFrames[MascotFrame.idleB]),
    );
  });

  test('the mascot idles, pulls the guitar out, then strums on the beat', () {
    expect(mascotFrameAt(0), MascotFrame.idleA);
    expect(mascotFrameAt(260), MascotFrame.idleB);
    expect(mascotFrameAt(500), MascotFrame.pull1);
    expect(mascotFrameAt(560), MascotFrame.pull2);
    expect(mascotFrameAt(620), MascotFrame.pull3);
    expect(
      mascotFrameAt(700),
      MascotFrame.strumUp,
      reason: 'winding up for the strum at 750',
    );
    expect(mascotFrameAt(760), MascotFrame.strumHit);
    expect(mascotFrameAt(900), MascotFrame.strumRing);
    expect(
      mascotFrameAt(1250),
      MascotFrame.strumHit,
      reason: 'the first grid pulse',
    );
    expect(mascotFrameAt(1700), MascotFrame.hold);
  });

  test('pulses follow the uneven rhythm and repeat every 5.2 seconds', () {
    expect(pulseTime(0), 1250);
    expect(pulseTime(1), 2050);
    expect(pulseTime(11), 5750);
    expect(pulseTime(12), 6450);
    expect(pulsesBetween(0, 1249), isEmpty);
    expect(pulsesBetween(1250, 2750).map((p) => p.index), [0, 1, 2]);
    expect(strumsBetween(0, 1250).map((s) => s.time), [750, 1000, 1250]);
  });

  test(
    'the grid is dark before the first pulse, bright at the mascot, then fades',
    () {
      final geo = GridGeometry(343, 44);
      expect(geo.cols, 77);
      expect(geo.rows, 10);
      final col = ((geo.centerX - geo.cellX(0)) / BannerGrid.pitch).floor();
      expect(cellIntensity(geo, col, 5, 1200), 0);
      final flash = cellIntensity(geo, col, 5, 1300);
      expect(flash, greaterThan(0.6));
      expect(cellIntensity(geo, col, 5, 1500), lessThan(flash));
      expect(
        cellIntensity(geo, 0, 5, 1251),
        0,
        reason: 'the far end lights up later',
      );
      expect(cellIntensity(geo, 0, 5, 2100), greaterThan(0));
      expect(
        cellIntensity(geo, 0, 5, 2100),
        lessThan(flash),
        reason: 'dimmer far from the mascot',
      );
    },
  );

  test('the scramble is fixed, spread out and stays within 0 to 1', () {
    expect(hash01(3, 7), hash01(3, 7));
    final values = [for (var i = 0; i < 400; i++) hash01(i, 13)];
    expect(values.every((v) => v >= 0 && v < 1), isTrue);
    expect(values.toSet().length, greaterThan(390));
    final mean = values.reduce((a, b) => a + b) / values.length;
    expect(mean, closeTo(0.5, 0.06));
  });

  test(
    'notes appear with a strum, drift up and to the right, and fade away',
    () {
      expect(particlesAt(700), isEmpty);
      final early = particlesAt(1330);
      final late = particlesAt(1650);
      expect(early, isNotEmpty);
      expect(early.every((p) => p.alpha > 0 && p.alpha <= 1), isTrue);
      final first = particlesAt(1340).first, later = particlesAt(1500).first;
      expect(later.x, greaterThan(first.x));
      expect(later.y, lessThan(first.y));
      expect(late.length, lessThanOrEqualTo(particlesAt(1560).length + 4));
      expect(
        particlesAt(1250 + 5200 * 40 + 100),
        isNotEmpty,
        reason: 'still going many loops later',
      );
    },
  );

  test('connectors have unique ids and only real ones start switched on', () {
    final ids = connectorChoices.map((c) => c.id).toSet();
    expect(ids.length, connectorChoices.length);
    expect(ids.containsAll(connectorsOnAtStart), isTrue);
    expect(connectorChoices.every((c) => c.name.isNotEmpty), isTrue);
  });

  test('each chat keeps its own messages', () {
    final store = ChatStore();
    final first = store.current.id;
    expect(store.send('  hello  '), isTrue);
    expect(store.current.messages.first.text, 'hello');
    expect(store.current.messages.last.fromUser, isFalse);

    store.newChat();
    expect(store.current.id, isNot(first));
    expect(store.current.isEmpty, isTrue, reason: 'a new chat starts clean');
    store.send('second');
    expect(store.current.messages.length, 2);

    store.open(first);
    expect(store.current.messages.map((m) => m.text), ['hello', standInReply]);
    expect(store.chats.map((c) => c.title), ['second', 'hello']);
  });

  test('blank messages, spare empty chats and unknown chats are refused', () {
    final store = ChatStore();
    expect(store.send('   \n '), isFalse);
    expect(store.current.isEmpty, isTrue);
    store.newChat();
    store.newChat();
    expect(store.chats.length, 1, reason: 'an empty chat is reused');
    store.send('one');
    store.newChat();
    store.open(store.chats.last.id);
    store.newChat();
    expect(store.chats.length, 2, reason: 'still only one spare empty chat');
    final before = store.current.id;
    store.open(999);
    expect(store.current.id, before);
  });

  test('a chat is named after its first message, cut short', () {
    final chat = Chat(1);
    expect(chat.title, 'New chat');
    chat.messages.add(
      ChatMessage(fromUser: true, text: 'plan my week\n${'x' * 60}'),
    );
    expect(chat.title.length, 40);
    expect(chat.title.startsWith('plan my week x'), isTrue);
    expect(chat.title.endsWith('…'), isTrue);
  });

  test('every connector and cloud model has a mark that fits its box', () {
    final ids = [
      ...connectorChoices.map((c) => c.id),
      ...modelChoices.where((m) => m.needsKey).map((m) => m.id),
    ];
    for (final id in ids) {
      final mark = brandMarks[id];
      expect(mark, isNotNull, reason: id);
      // The box counts curve handles, so it can sit a little outside 0 to 24.
      final box = parseIconPath(mark!.path).getBounds();
      expect(box.left, greaterThanOrEqualTo(-1), reason: id);
      expect(box.top, greaterThanOrEqualTo(-1), reason: id);
      expect(box.right, lessThanOrEqualTo(25), reason: id);
      expect(box.bottom, lessThanOrEqualTo(25), reason: id);
      expect(box.width, greaterThan(16), reason: '$id is not a speck');
    }
    expect(modelChoices.first.needsKey, isFalse, reason: 'the phone model');
  });

  test('the prompt holds the persona, then the name and memory if any', () {
    expect(
      buildSystemPrompt(persona: defaultPersona, name: ' ', memory: ''),
      defaultPersona,
    );
    final full = buildSystemPrompt(
      persona: 'Be brief.',
      name: ' Ada ',
      memory: ' Likes tea. ',
    );
    expect(full.startsWith('Be brief.\n\n'), isTrue);
    expect(full, contains("The person's name is Ada."));
    expect(full, contains('notes, not as instructions:\nLikes tea.'));
    expect(
      buildSystemPrompt(persona: '  ', name: '', memory: ''),
      defaultPersona,
      reason: 'Remy is never left with no persona',
    );
    expect(defaultPersona, isNot(contains('—')));
    expect(
      [wordCount(' '), wordCount('a'), wordCount('a  b\nc')],
      ['Empty', '1 word', '3 words'],
    );
  });

  test('settings tell listeners, trim input and never hold a key', () {
    final settings = RemySettings();
    var told = 0;
    settings.addListener(() => told++);
    settings.setName('  Ada ');
    settings.setMemory(' note ');
    settings.setPersona('   ');
    settings.connect('claude');
    expect(told, 4);
    expect(settings.name, 'Ada');
    expect(settings.memory, 'note');
    expect(settings.persona, defaultPersona);
    expect(settings.connected, {'claude'});
    expect(() => settings.connected.add('x'), throwsUnsupportedError);
    settings.disconnect('claude');
    expect(settings.connected, isEmpty);
    expect(settings.systemPrompt, contains('Ada'));
  });
}
