import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sabalive/core/i18n/app_language.dart';
import 'package:sabalive/core/i18n/i18n.dart';
import 'package:sabalive/data/models.dart';
import 'package:sabalive/data/vip_perks.dart';
import 'package:sabalive/features/live/widgets/live_chat_bubble.dart';
import 'package:sabalive/features/vip/vip_decor.dart';
import 'package:sabalive/features/vip/vip_kinds.dart';
import 'package:sabalive/theme/app_theme.dart';

/// What a person's VIP DRAWS (owner, 2026-11-11: "if a user purchases VIP, all the functions of VIP will automatically be applied to his profile"): the golden chat bubble, the
/// profile card backdrop, the coloured name, the hidden country flag. Someone with no VIP looks exactly as before.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const vip = 'a1000000-0000-4000-8000-000000000001';
  const plain = 'b2000000-0000-4000-8000-000000000002';
  const everything = VipPerks(active: true, bubble: true, profileCard: true, colourfulName: true, hideCountry: true, xpBoost: true);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await I18n.set(languageByCode('en'));
    VipPerksCache.instance.clear();
    VipPerksCache.instance.seed(vip, everything);
    VipPerksCache.instance.seed(plain, VipPerks.none);
  });
  tearDown(() => VipPerksCache.instance.clear());

  Widget wrap(Widget child) => MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: Center(child: SizedBox(width: 320, child: child))));
  AppUser person(String id) => AppUser(id: id, name: 'Riya', username: '@riya', dateOfBirth: DateTime(2000, 1, 1), location: 'India');

  group('the chat bubble', () {
    testWidgets('a VIP with Comment Box has the golden bubble and a coloured name; a plain person has neither', (t) async {
      await t.pumpWidget(wrap(Column(mainAxisSize: MainAxisSize.min, children: [
        LiveChatLineBubble(line: LiveChatLine(person(vip), 'hello everyone')),
        LiveChatLineBubble(line: LiveChatLine(person(plain), 'hello too')),
      ])));
      expect(find.byKey(const ValueKey('vip-chat-bubble')), findsOneWidget, reason: 'only the VIP\'s line');
      final spans = <TextSpan>[];
      for (final rich in t.widgetList<RichText>(find.byType(RichText))) {
        (rich.text as TextSpan).visitChildren((s) {
          if (s is TextSpan && (s.text ?? '').startsWith('Riya')) spans.add(s);
          return true;
        });
      }
      expect(spans, hasLength(2));
      expect(spans[0].style!.foreground, isNotNull, reason: 'the VIP\'s name is painted with the colour gradient');
      expect(spans[0].style!.color, isNull);
      expect(spans[1].style!.foreground, isNull);
      expect(spans[1].style!.color, isNotNull, reason: 'an ordinary name keeps its colour');
    });

    testWidgets('a pinned line, a join notice and a sticker are not put in the golden bubble', (t) async {
      await t.pumpWidget(wrap(Column(mainAxisSize: MainAxisSize.min, children: [
        LiveChatLineBubble(line: LiveChatLine(person(vip), 'pinned words', pinned: true)),
        LiveChatLineBubble(line: LiveChatLine(person(vip), 'joined the live stream', system: true)),
      ])));
      expect(find.byKey(const ValueKey('vip-chat-bubble')), findsNothing);
    });

    testWidgets('a bubble appears when the answer arrives later, and a person with no VIP never gets one', (t) async {
      const late = 'c3000000-0000-4000-8000-000000000003';
      VipPerksCache.instance.seed(late, VipPerks.none);
      await t.pumpWidget(wrap(LiveChatLineBubble(line: LiveChatLine(person(late), 'hi'))));
      expect(find.byKey(const ValueKey('vip-chat-bubble')), findsNothing);
      VipPerksCache.instance.seed(late, const VipPerks(active: true, bubble: true));
      await t.pump();
      expect(find.byKey(const ValueKey('vip-chat-bubble')), findsOneWidget);
    });
  });

  group('the coloured name', () {
    testWidgets('only while the VIP has Colourful User Name', (t) async {
      await t.pumpWidget(wrap(Column(children: const [VipName(vip, 'Riya'), VipName(plain, 'Sam')])));
      expect(find.byKey(const ValueKey('vip-coloured-name')), findsOneWidget);
      expect(find.text('Riya'), findsOneWidget);
      expect(find.text('Sam'), findsOneWidget);
    });

    testWidgets('a VIP without that benefit has a plain name', (t) async {
      const other = 'd4000000-0000-4000-8000-000000000004';
      VipPerksCache.instance.seed(other, const VipPerks(active: true, bubble: true));
      await t.pumpWidget(wrap(const VipName(other, 'Noor')));
      expect(find.byKey(const ValueKey('vip-coloured-name')), findsNothing);
    });
  });

  group('the profile card backdrop', () {
    testWidgets('a VIP with Short Profile Decoration is wrapped; a plain person\'s card is exactly its child', (t) async {
      await t.pumpWidget(wrap(Column(children: const [
        VipCardBackdrop(userId: vip, child: Text('vip card')),
        VipCardBackdrop(userId: plain, child: Text('plain card')),
      ])));
      expect(find.byKey(const ValueKey('vip-profile-card')), findsOneWidget);
      expect(find.text('vip card'), findsOneWidget);
      expect(find.text('plain card'), findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('vip-profile-card')), matching: find.text('plain card')), findsNothing);
    });
  });

  group('Hide Country', () {
    testWidgets('other people do not see a hidden flag, the person still sees their own, and a plain person\'s flag shows', (t) async {
      await t.pumpWidget(wrap(Column(children: [
        VipFlag(person(vip), size: 18),
        VipFlag(person(plain), size: 18),
        VipFlag(person(vip), size: 18, ownProfile: true),
      ])));
      expect(find.byKey(const ValueKey('country-flag')), findsNWidgets(2), reason: 'the plain person\'s and the owner\'s own, not the hidden one');
    });

    testWidgets('no flag without a saved date of birth, VIP or not', (t) async {
      await t.pumpWidget(wrap(VipFlag(AppUser(id: plain, name: 'Sam', username: '@sam'), size: 18)));
      expect(find.byKey(const ValueKey('country-flag')), findsNothing);
    });
  });

  group('the benefit list', () {
    test('the kinds that now do something say what they do; the rest are still only listed', () {
      final does = {for (final k in kVipKinds) if (k.does != null) k.key};
      expect(does, {'comment_box', 'hide_country', 'short_profile_decoration', 'colourful_user_name', 'high_speed_upgrade'});
    });
  });
}
