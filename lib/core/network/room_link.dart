import 'dart:async';

import 'package:flutter/foundation.dart';

/// How good a connection is, as far as a person needs to hear about it.
enum LinkQuality { good, weak, lost }

/// Agora's `QualityType` value (0 unknown, 1 excellent, 2 good, 3 poor, 4 bad, 5 very bad, 6 down, 7 unsupported, 8 detecting) as a [LinkQuality]. Unknown, unsupported and
/// "detecting" say nothing, so they count as good: a notice is only for a connection that is known to be bad.
LinkQuality linkFromAgora(int quality) => switch (quality) {
      3 || 4 => LinkQuality.weak,
      5 || 6 => LinkQuality.lost,
      _ => LinkQuality.good,
    };

/// LiveKit's `ConnectionQuality` name (unknown, lost, poor, good, excellent) as a [LinkQuality].
LinkQuality linkFromLiveKit(String quality) => switch (quality) {
      'poor' => LinkQuality.weak,
      'lost' => LinkQuality.lost,
      _ => LinkQuality.good,
    };

/// What a live room tells the person about the INTERNET, so a frozen picture or a message that does not go out is not mistaken for an app fault (owner, 2026-11-16: "bad
/// internet causes issues leading the user to believe it is an app issue").
///
/// Three things feed it: how good THIS phone's connection to the media server is ([mine]), how good the HOST's is as the media server sees it ([host], only a viewer asks),
/// and whether the live data link to our server (the chat / seat Realtime channel) is up ([server]). Each is delayed a little before it shows ([showAfter]) and before it goes
/// away ([hideAfter]), because a connection quality flickers from one report to the next and a banner that blinks is worse than none.
/// [notice] is the one sentence to show (or null): the worst thing first. The reconnecting / failure banner that already exists comes before it, in `ConnectionBanner`.
class RoomLink extends ChangeNotifier {
  RoomLink({this.showAfter = const Duration(seconds: 3), this.hideAfter = const Duration(seconds: 4), this.serverShowAfter = const Duration(seconds: 5)});

  final Duration showAfter;
  final Duration hideAfter;

  /// The data link drops and comes back by itself all the time (the phone changes network, the app goes to the back): only a drop that lasts is worth saying.
  final Duration serverShowAfter;

  LinkQuality _mine = LinkQuality.good;
  LinkQuality _host = LinkQuality.good;
  bool _serverDown = false;
  Timer? _mineTimer;
  Timer? _hostTimer;
  Timer? _serverTimer;
  LinkQuality _mineWanted = LinkQuality.good;
  LinkQuality _hostWanted = LinkQuality.good;
  bool _serverWanted = false;
  bool _disposed = false;

  LinkQuality get mineQuality => _mine;
  LinkQuality get hostQuality => _host;
  bool get serverDown => _serverDown;

  /// This phone's own connection to the media server, from the latest report.
  void mine(LinkQuality q) {
    if (_disposed || q == _mineWanted) return;
    _mineWanted = q;
    _mineTimer?.cancel();
    _mineTimer = Timer(q == LinkQuality.good ? hideAfter : showAfter, () {
      if (_mine == _mineWanted) return;
      _mine = _mineWanted;
      _changed();
    });
  }

  /// The host's connection, as the media server reports it to a viewer.
  void host(LinkQuality q) {
    if (_disposed || q == _hostWanted) return;
    _hostWanted = q;
    _hostTimer?.cancel();
    _hostTimer = Timer(q == LinkQuality.good ? hideAfter : showAfter, () {
      if (_host == _hostWanted) return;
      _host = _hostWanted;
      _changed();
    });
  }

  /// The live data link (the chat / seats channel): [up] false when it dropped or timed out, true when it is (back) connected.
  void server({required bool up}) {
    if (_disposed || _serverWanted == !up) return;
    _serverWanted = !up;
    _serverTimer?.cancel();
    if (up) {
      if (_serverDown) {
        _serverDown = false;
        _changed();
      }
      return;
    }
    _serverTimer = Timer(serverShowAfter, () {
      if (_serverDown == _serverWanted) return;
      _serverDown = _serverWanted;
      _changed();
    });
  }

  /// The sentence to show, or null. The order is: the data link is down, this phone's connection is very weak, then weak, then the host's.
  String? get notice {
    if (_serverDown) return 'No internet connection. Trying to reconnect…';
    if (_mine == LinkQuality.lost) return 'Your internet is very weak. Voice and video may stop.';
    if (_mine == LinkQuality.weak) return 'Your internet is weak. Voice and video may freeze.';
    if (_host != LinkQuality.good) return "The host's internet is weak. The stream may freeze.";
    return null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _mineTimer?.cancel();
    _hostTimer?.cancel();
    _serverTimer?.cancel();
    super.dispose();
  }
}
