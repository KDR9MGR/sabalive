import 'dart:async';

import 'package:flutter/material.dart' hide Text;

import '../../../core/i18n/text.dart';
import '../../../theme/app_colors.dart';
import 'room_effect_switch.dart';
import 'tool_grid.dart';

/// The "Room Effect" tile of the live's Tools / More sheet (see [RoomEffectSwitch]): one tap flips it for this phone and says what it now does. It is lit gold while it is ON (gift sounds
/// muted for this person). The tile is built each time the sheet opens, so it always shows the current state.
///
/// [say] shows the confirmation (a screen passes its own snack bar); without it the app's SnackBar is used on [context].
ToolSpec roomEffectToolSpec(BuildContext context, {void Function(String message)? say, RoomEffectSwitch? setting}) {
  final s = setting ?? RoomEffectSwitch.instance;
  final on = s.on;
  return ToolSpec(
    on ? Icons.auto_awesome_rounded : Icons.auto_awesome_outlined,
    'Room Effect',
    on ? AppColors.gold : const Color(0xFFA78BFA),
    () {
      final next = !s.on;
      unawaited(s.set(next));
      final message = next ? 'Room Effect on: gift sounds are muted for you' : 'Room Effect off: gift sounds play';
      if (say != null) {
        say(message);
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
      }
    },
  );
}
