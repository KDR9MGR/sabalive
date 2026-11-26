import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter_svga/flutter_svga.dart' show MovieEntity, SVGACache, SVGAParser;
import 'package:http/http.dart' as http;

import 'device_performance.dart';
import 'svga_cost.dart';

/// Thrown instead of decoding a gift animation that would need more memory than light mode allows (see [DevicePerformance.maxDecodedSvgaBytes]). The players treat it like any
/// animation that cannot be read: the gift shows as its picture / emoji.
class HeavyEffectSkipped implements Exception {
  const HeavyEffectSkipped(this.url, this.needBytes, this.limitBytes);
  final String url;
  final int needBytes;
  final int limitBytes;

  @override
  String toString() => 'HeavyEffectSkipped: needs ${(needBytes / 1048576).round()} MB decoded, light mode allows ${(limitBytes / 1048576).round()} MB';
}

/// Decoded SVGA animations kept in memory, so a gift tile or a repeated gift effect draws at once.
///
/// flutter_svga keeps only the raw FILE on disk: every time a tile was built the file was inflated and parsed again on the UI thread, so opening the gift sheet a second
/// time was as slow as the first, and sixty tiles meant sixty decodes. Here a decoded movie is kept and a decode that is already running is shared by everyone asking for
/// the same file.
///
/// Two rules keep that safe:
///  * A movie from here is SHARED, so it is marked `autorelease = false`: flutter_svga's player otherwise frees a movie's pictures when the player goes away, which would
///    leave the next user of the cached movie with nothing to draw. Nothing here frees one by hand either (a movie that is still on screen when it is pushed out is simply
///    forgotten and the garbage collector releases it once it is off screen).
///  * The memory is bounded in BYTES, not only in number: a gift file is a full-screen effect and its decoded pictures can be several megabytes, so only the most recently
///    used movies that fit in [maxBytes] (and [capacity]) are kept; a movie bigger than [maxBytes] on its own is used and not kept.
///
/// In LIGHT mode ([maxDecodedBytes] gives a limit) the file is read first and its decoded size worked out from the pictures' headers ([estimateSvgaDecodedBytes], in an isolate):
/// a file that would need more than the limit is not decoded at all ([HeavyEffectSkipped]). Without a limit (every standard phone) the file goes straight to flutter_svga
/// exactly as before. [configure] changes the size of the memory kept (light mode keeps less).
class GiftMovieCache {
  GiftMovieCache({
    this.capacity = 48,
    this.maxBytes = 64 * 1024 * 1024,
    Future<MovieEntity> Function(String url)? decode,
    int Function(MovieEntity movie)? sizeOf,
    int? Function()? maxDecodedBytes,
    Future<Uint8List?> Function(String url)? fetchBytes,
    Future<int> Function(Uint8List bytes)? estimate,
    Future<MovieEntity> Function(Uint8List bytes)? decodeBytes,
  })  : _decode = decode ?? SVGAParser.shared.decodeFromURL,
        _sizeOf = sizeOf ?? _decodedBytes,
        _maxDecodedBytes = maxDecodedBytes ?? (() => null),
        _fetchBytes = fetchBytes ?? _defaultFetch,
        _estimate = estimate ?? _defaultEstimate,
        _decodeBytes = decodeBytes ?? SVGAParser.shared.decodeFromBuffer;

  /// The one the app's gift tiles and gift effects share (light mode reads [DevicePerformance]).
  static final GiftMovieCache instance = GiftMovieCache(maxDecodedBytes: () => DevicePerformance.instance.maxDecodedSvgaBytes);

  int capacity;
  int maxBytes;
  final Future<MovieEntity> Function(String url) _decode;
  final int Function(MovieEntity movie) _sizeOf;
  final int? Function() _maxDecodedBytes;
  final Future<Uint8List?> Function(String url) _fetchBytes;
  final Future<int> Function(Uint8List bytes) _estimate;
  final Future<MovieEntity> Function(Uint8List bytes) _decodeBytes;
  final LinkedHashMap<String, MovieEntity> _movies = LinkedHashMap();
  final Map<String, int> _sizes = {};
  final Map<String, Future<MovieEntity>> _running = {};

  /// What each file needs decoded, worked out once per run (light mode only).
  final Map<String, int> _costs = {};
  int _bytes = 0;

  /// How many decoded movies are held now, and how many bytes they take (tests).
  int get length => _movies.length;
  int get bytes => _bytes;

  /// What a decoded movie costs in memory: its pictures, 4 bytes a pixel.
  static int _decodedBytes(MovieEntity movie) {
    var total = 0;
    for (final image in movie.bitmapCache.values) {
      total += image.width * image.height * 4;
    }
    return total;
  }

  /// The file's bytes the way flutter_svga would get them: its own file cache first, else the network (and kept in that cache).
  static Future<Uint8List?> _defaultFetch(String url) async {
    final cached = await SVGACache.shared.getRawBytes(url);
    if (cached != null) return cached;
    final response = await http.get(Uri.parse(url));
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) return null;
    final bytes = Uint8List.fromList(response.bodyBytes);
    await SVGACache.shared.putRawBytes(url, bytes);
    return bytes;
  }

  static Future<int> _defaultEstimate(Uint8List bytes) => compute(estimateSvgaDecodedBytes, bytes);

  /// Keeps less (or more) memory: the new limits apply now (the least recently used movies go first).
  void configure({int? capacity, int? maxBytes}) {
    if (capacity != null) this.capacity = capacity;
    if (maxBytes != null) this.maxBytes = maxBytes;
    _trim();
  }

  /// The decoded movie for [url]: from memory, from a decode already running, or decoded now (the file comes from the SVGA file cache, or the network the first time).
  /// Throws [HeavyEffectSkipped] in light mode for a file that needs too much memory.
  Future<MovieEntity> load(String url) {
    final hit = _movies.remove(url);
    if (hit != null) {
      _movies[url] = hit; // most recently used goes last
      return Future.value(hit);
    }
    return _running[url] ??= _decodeFor(url).then((movie) {
      movie.autorelease = false; // shared: no player may free it (see above)
      _keep(url, movie);
      return movie;
    }).whenComplete(() {
      _running.remove(url); // a block body: returning the removed future from here would make it wait for itself
    });
  }

  Future<MovieEntity> _decodeFor(String url) async {
    final limit = _maxDecodedBytes();
    if (limit == null) return _decode(url); // a standard phone: exactly what the app always did
    final known = _costs[url];
    if (known != null && known > limit) throw HeavyEffectSkipped(url, known, limit);
    Uint8List? bytes;
    try {
      bytes = await _fetchBytes(url);
    } catch (_) {
      bytes = null;
    }
    if (bytes == null) return _decode(url); // could not read it here: the normal path reports its own error
    final cost = known ?? await _estimate(bytes);
    _costs[url] = cost;
    if (cost > limit) throw HeavyEffectSkipped(url, cost, limit);
    return _decodeBytes(bytes);
  }

  void _keep(String url, MovieEntity movie) {
    final size = _sizeOf(movie);
    if (size > maxBytes) return; // too big to keep: used once, then forgotten
    _movies[url] = movie;
    _sizes[url] = size;
    _bytes += size;
    _trim();
  }

  void _trim() {
    while (_movies.length > 1 && (_movies.length > capacity || _bytes > maxBytes)) {
      final oldest = _movies.keys.first;
      _movies.remove(oldest);
      _bytes -= _sizes.remove(oldest) ?? 0;
    }
  }

  /// Decodes [urls] one after another, [gap] apart, so the first page of the gift sheet is ready before it is opened without a burst of decoding on the UI thread.
  /// A file that cannot be read is skipped.
  Future<void> prewarm(Iterable<String> urls, {Duration gap = const Duration(milliseconds: 400)}) async {
    for (final url in urls) {
      try {
        await load(url);
      } catch (_) {}
      await Future<void>.delayed(gap);
    }
  }

  void clear() {
    _movies.clear();
    _sizes.clear();
    _bytes = 0;
  }
}

/// How long the phone keeps the files it has downloaded for animations. flutter_svga's own defaults are 7 days and 100 MB, after which every gift, frame and effect is
/// fetched all over again; the panel's files rarely change (a changed file has a new address), so they are kept much longer. Call once at start.
void configureMediaCaches() {
  SVGACache.shared.setMaxAge(const Duration(days: 60));
  SVGACache.shared.setMaxCacheSize(250 * 1024 * 1024);
}
