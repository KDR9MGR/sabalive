import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sabalive/core/media/effect_sound.dart';
import 'package:sabalive/core/widgets/remote_media.dart';
import 'package:sabalive/data/models.dart';
import 'package:sabalive/data/store_repository.dart';
import 'package:sabalive/features/live/widgets/room_effect.dart';
import 'package:sabalive/features/live/widgets/room_effect_switch.dart';
import 'package:sabalive/features/live/widgets/room_effect_tool.dart';
import 'package:sabalive/features/live/widgets/tool_grid.dart';

/// The "Room Effect" switch (owner, 2026-11-14): "which user taps and enables room effect, for that user the gifts audio will be mute", in audio and video lives.
/// It is a setting of one phone: ON mutes the sound of GIFT effects there (the animation still shows); entry effects and everybody else's phones are untouched.
class _FakeSound implements EffectSound {
  @override
  Future<void> stop() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RoomEffectSwitch.instance.resetForTest();
  });
  tearDown(() => RoomEffectSwitch.instance.resetForTest());

  group('the rule', () {
    test('the sound of a gift effect is muted only by the switch; nothing is unmuted by it', () {
      // receiverRule = the old rule (a receiver, or a sender with the microphone closed)
      expect(effectSoundAudible(receiverRule: true, isGift: true, roomEffectOn: false), isTrue, reason: 'off (the default): gift sounds play as always');
      expect(effectSoundAudible(receiverRule: true, isGift: true, roomEffectOn: true), isFalse, reason: 'on: muted for this person');
      expect(effectSoundAudible(receiverRule: false, isGift: true, roomEffectOn: false), isFalse, reason: 'not a receiver: silent as before');
      expect(effectSoundAudible(receiverRule: false, isGift: true, roomEffectOn: true), isFalse, reason: 'the switch never turns a sound ON');
    });

    test('entry effects are not touched by the switch', () {
      expect(effectSoundAudible(receiverRule: true, isGift: false, roomEffectOn: true), isTrue);
      expect(effectSoundAudible(receiverRule: true, isGift: false, roomEffectOn: false), isTrue);
    });
  });

  group('the setting', () {
    test('off by default; on is remembered and comes back after a restart', () async {
      expect(RoomEffectSwitch.instance.on, isFalse);
      await RoomEffectSwitch.instance.set(true);
      expect(RoomEffectSwitch.instance.on, isTrue);
      expect((await SharedPreferences.getInstance()).getBool(RoomEffectSwitch.prefsKey), isTrue);

      RoomEffectSwitch.instance.resetForTest(); // "the app was closed"
      expect(RoomEffectSwitch.instance.on, isFalse);
      await RoomEffectSwitch.instance.restore();
      expect(RoomEffectSwitch.instance.on, isTrue);

      await RoomEffectSwitch.instance.set(false);
      RoomEffectSwitch.instance.resetForTest();
      await RoomEffectSwitch.instance.restore();
      expect(RoomEffectSwitch.instance.on, isFalse);
    });

    test('listeners hear a change once, and a repeat of the same value not at all', () async {
      var heard = 0;
      void listener() => heard++;
      RoomEffectSwitch.instance.addListener(listener);
      addTearDown(() => RoomEffectSwitch.instance.removeListener(listener));
      await RoomEffectSwitch.instance.set(true);
      await RoomEffectSwitch.instance.set(true);
      await RoomEffectSwitch.instance.set(false);
      expect(heard, 2);
    });
  });

  group('the tile in the Tools / More sheet', () {
    Future<ToolSpec> spec(WidgetTester t, List<String> said) async {
      late ToolSpec s;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
        s = roomEffectToolSpec(context, say: said.add);
        return const SizedBox();
      }))));
      return s;
    }

    testWidgets('it is called Room Effect, is not lit while off, and one tap turns it on and says what it does', (t) async {
      final said = <String>[];
      final off = await spec(t, said);
      expect(off.label, 'Room Effect');
      expect(off.icon, Icons.auto_awesome_outlined);
      off.onTap();
      await t.pump();
      expect(RoomEffectSwitch.instance.on, isTrue);
      expect(said, ['Room Effect on: gift sounds are muted for you']);
    });

    testWidgets('opened again while on, it is lit; a tap turns it off and says so', (t) async {
      await RoomEffectSwitch.instance.set(true);
      final said = <String>[];
      final on = await spec(t, said);
      expect(on.icon, Icons.auto_awesome_rounded, reason: 'the tile shows the state when the sheet opens');
      on.onTap();
      await t.pump();
      expect(RoomEffectSwitch.instance.on, isFalse);
      expect(said, ['Room Effect off: gift sounds play']);
    });

    testWidgets('without a say callback the message is shown as a snack bar', (t) async {
      late ToolSpec s;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (context) {
        s = roomEffectToolSpec(context);
        return const SizedBox();
      }))));
      s.onTap();
      await t.pump();
      expect(find.text('Room Effect on: gift sounds are muted for you'), findsOneWidget);
    });
  });

  group('what is really played', () {
    const rose = Gift('g', 'Rose', '🌹', 10, soundUrl: 'https://x.co/pop.mp3');
    final fire = StoreItem(id: 'i', category: StoreCategory.entryEffect, name: 'Fire Entry', emoji: '🔥', priceCoins: 1, durationDays: 7, soundUrl: 'https://x.co/whoosh.mp3');

    Future<List<String>> play(WidgetTester t, RoomEffect effect) async {
      final started = <String>[];
      final old = EffectSounds.starter;
      EffectSounds.starter = (url) {
        started.add(url);
        return _FakeSound();
      };
      addTearDown(() => EffectSounds.starter = old);
      final c = RoomEffectController();
      addTearDown(c.dispose);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [RoomEffectLayer(controller: c)]))));
      c.enqueue(effect);
      await t.pump();
      await t.pump(const Duration(milliseconds: 2400));
      return started;
    }

    testWidgets('switch off: a gift\'s sound starts with the effect (as always)', (t) async {
      final started = await play(t, RoomEffect.gift(gift: rose, senderName: 'Sam', senderId: 'a'));
      expect(started, ['https://x.co/pop.mp3']);
    });

    testWidgets('switch ON: the same gift shows (the animation is there) but starts no sound', (t) async {
      await RoomEffectSwitch.instance.set(true);
      final started = await play(t, RoomEffect.gift(gift: rose, senderName: 'Sam', senderId: 'a'));
      expect(started, isEmpty);
    });

    // what the player is TOLD: an SVGA carries audio layers of its own that only `silenceEmbeddedAudio` silences (an MP4's soundtrack listens to `muted`), so the switch must set both
    Future<RemoteMedia> shown(WidgetTester t, RoomEffect effect) async {
      final c = RoomEffectController();
      addTearDown(c.dispose);
      await t.pumpWidget(MaterialApp(home: Scaffold(body: Stack(children: [RoomEffectLayer(controller: c)]))));
      c.enqueue(effect);
      await t.pump(); // the first frame of the effect: the player exists before its file fails to load in a test
      final player = t.widget<RemoteMedia>(find.byType(RemoteMedia));
      // let the effect run out and take the tree down, so no timer is left pending
      await t.pump(const Duration(seconds: 15));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 15));
      return player;
    }

    testWidgets('an SVGA gift (its sound is INSIDE the file): switch off plays it, switch ON silences it', (t) async {
      const svga = Gift('g2', 'Crown', '👑', 99, iconUrl: 'https://x.co/crown.svga');
      final off = await shown(t, RoomEffect.gift(gift: svga, senderName: 'Sam', senderId: 'a'));
      expect(off.silenceEmbeddedAudio, isFalse, reason: 'off (the default): the gift sounds as always');
      expect(off.muted, isFalse);

      await RoomEffectSwitch.instance.set(true);
      final on = await shown(t, RoomEffect.gift(gift: svga, senderName: 'Sam', senderId: 'a'));
      expect(on.silenceEmbeddedAudio, isTrue, reason: 'the SVGA\'s own audio layers are silenced');
      expect(on.muted, isTrue, reason: 'and an MP4\'s soundtrack is muted');
    });

    testWidgets('an MP4 gift: the same two flags follow the switch', (t) async {
      const mp4 = Gift('g3', 'Car', '🚗', 500, iconUrl: 'https://x.co/car.mp4');
      expect((await shown(t, RoomEffect.gift(gift: mp4, senderName: 'Sam', senderId: 'a'))).silenceEmbeddedAudio, isFalse);
      await RoomEffectSwitch.instance.set(true);
      final on = await shown(t, RoomEffect.gift(gift: mp4, senderName: 'Sam', senderId: 'a'));
      expect((on.silenceEmbeddedAudio, on.muted), (true, true));
    });

    testWidgets('a gift this phone was not sent to is silenced too (an SVGA used to keep its sound), switch or not', (t) async {
      const svga = Gift('g2', 'Crown', '👑', 99, iconUrl: 'https://x.co/crown.svga');
      final other = await shown(t, RoomEffect.gift(gift: svga, senderName: 'Sam', senderId: 'a', playSound: false));
      expect(other.silenceEmbeddedAudio, isTrue);
    });

    testWidgets('an ENTRY effect in SVGA keeps its sound with the switch on (the switch is about gifts)', (t) async {
      await RoomEffectSwitch.instance.set(true);
      final entry = StoreItem(id: 'e', category: StoreCategory.entryEffect, name: 'Fire Entry', emoji: '🔥', priceCoins: 1, durationDays: 7, assetUrl: 'https://x.co/fire.svga');
      final m = await shown(t, RoomEffect.entry(item: entry, senderName: 'Sam', senderId: 'a'));
      expect(m.silenceEmbeddedAudio, isFalse);
    });

    testWidgets('switch ON: an entry effect still plays its sound (the switch is about gifts)', (t) async {
      await RoomEffectSwitch.instance.set(true);
      final started = await play(t, RoomEffect.entry(item: fire, senderName: 'Sam', senderId: 'a'));
      expect(started, ['https://x.co/whoosh.mp3']);
    });
  });
}
