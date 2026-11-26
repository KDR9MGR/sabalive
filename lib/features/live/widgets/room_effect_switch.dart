import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The "Room Effect" switch of a live (owner, 2026-11-14: "room effect in both audio and video live: which user taps and enables room effect, for that user the gifts audio will be mute").
///
/// It is a setting of THIS phone, in the Tools sheet (host, audio and video) and the More sheet (viewers, audio and video). ON = the sound that comes with a gift's effect is not played
/// on this phone; the animation is still shown. Nobody else is affected: other phones keep playing the sound by the usual rule ([RoomEffect.playSound]: the people a gift was sent to).
/// It is meant for a host or seat guest whose microphone would pick the gift's sound up from the speaker and send it back into the live (the app's own sounds are unknown to the echo
/// canceller), and it is remembered between lives. OFF (the default) = gift sounds play as always. Entry effects are not touched: the switch is about gifts.
class RoomEffectSwitch extends ChangeNotifier {
  RoomEffectSwitch._();

  static final RoomEffectSwitch instance = RoomEffectSwitch._();

  /// Where the choice is kept on the phone.
  static const prefsKey = 'room_effect_mutes_gift_sound';

  bool _on = false;

  /// Is the switch on, i.e. are gift sounds muted for this person?
  bool get on => _on;

  /// Reads the saved choice (called once at app start, before any live). Never throws: no answer = off.
  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(prefsKey) ?? false;
      if (saved != _on) {
        _on = saved;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('room effect switch restore: $e');
    }
  }

  /// Turns the switch on or off and remembers it. The change is felt at once (the NEXT gift effect plays, or does not play, its sound); a failure to save only means it is forgotten
  /// at the next app start.
  Future<void> set(bool value) async {
    if (value == _on) return;
    _on = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, value);
    } catch (e) {
      debugPrint('room effect switch save: $e');
    }
  }

  @visibleForTesting
  void resetForTest() {
    _on = false;
  }
}

/// Does THIS phone play the sound of an effect? [receiverRule] is the old rule (the effect says this phone is one of the people the gift was sent to, or its sender with the microphone
/// closed); the Room Effect switch then mutes the sound of GIFT effects on top of it. Entry effects are never muted by the switch.
bool effectSoundAudible({required bool receiverRule, required bool isGift, required bool roomEffectOn}) => receiverRule && !(isGift && roomEffectOn);
