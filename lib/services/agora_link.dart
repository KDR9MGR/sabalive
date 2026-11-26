import 'package:agora_rtc_engine/agora_rtc_engine.dart' show QualityType, QualityTypeExt;

import '../core/network/room_link.dart';

/// The worse of an Agora uplink and downlink quality, as a [LinkQuality] (see [linkFromAgora]).
LinkQuality linkOfAgora(QualityType tx, QualityType rx) {
  final a = linkFromAgora(tx.value());
  final b = linkFromAgora(rx.value());
  return a.index >= b.index ? a : b;
}
