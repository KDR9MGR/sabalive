import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_svga/flutter_svga.dart';
import 'package:video_player/video_player.dart';

import '../media/disk_cached_image.dart';
import '../media/effect_file_cache.dart';
import '../media/video_effect_guard.dart';

enum MediaKind { svga, svg, video, animatedImage, image }

/// What a panel-uploaded file is, from its extension (ignoring any query string,
/// e.g. a signed URL). The panel accepts SVGA, SVG, MP4, WebP, GIF and PNG/JPG; GIF
/// and WebP may be animated, SVG is a plain vector picture (not SVGA), anything
/// unrecognised is treated as a still image.
MediaKind mediaKindFor(String url) {
  final path = Uri.tryParse(url)?.path ?? url;
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  return switch (ext) {
    'svga' => MediaKind.svga,
    'svg' => MediaKind.svg,
    'mp4' || 'webm' || 'mov' || 'm4v' => MediaKind.video,
    'gif' || 'webp' => MediaKind.animatedImage,
    _ => MediaKind.image,
  };
}

typedef SvgaLoader = Future<MovieEntity> Function(String url);
typedef ImageBytesLoader = Future<Uint8List> Function(String url);

/// How long a GIF / WebP frame is held. A frame that asks for under 20 ms
/// (converters often write 0 or 10 ms) is shown for 100 ms, as browsers do —
/// Flutter's own `Image.network` honours the raw value and plays those files
/// far too fast.
Duration normalizedFrameDelay(Duration d) =>
    d < const Duration(milliseconds: 20) ? const Duration(milliseconds: 100) : d;

/// Plays whatever file the admin panel uploaded — SVGA animations, MP4 video,
/// and animated WebP / GIF / static images — in motion. The app used to show
/// everything with a plain `Image.network`, which cannot play SVGA or MP4 at
/// all, so uploads that "synced" never actually animated.
///
///  - [loop]: repeat forever (banners, store previews). Off for one-shot effects
///    (a gift, an entry effect), which call [onFinished] when they end.
///  - [fallback]: shown while loading and if the file can't be played (usually
///    the emoji), and a one-shot effect still reports [onFinished] after a
///    failure so nothing waits on it forever.
class RemoteMedia extends StatelessWidget {
  const RemoteMedia(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.loop = true,
    this.loopFrom = 0,
    this.animate = true,
    this.muted = true,
    this.onFinished,
    this.onError,
    this.onPlaying,
    this.speed = 1,
    this.silenceEmbeddedAudio = false,
    this.fallback,
    this.svgaLoader,
    this.imageLoader,
  });

  final String url;
  final BoxFit fit;
  final bool loop;

  /// An SVGA that loops: 0 = the whole file every time; 0.55 = play it once from the start, then keep repeating only from 55% of
  /// the way on (an opening flash that should not come back every cycle). Only for [loop]ed SVGA.
  final double loopFrom;

  /// False for small thumbnails (a grid of gifts): an SVGA shows its first
  /// frame without playing, an MP4 shows its first frame paused (a few at a
  /// time — video decoders are limited; the rest show the [fallback]), and a
  /// GIF / WebP shows its first frame.
  final bool animate;
  final bool muted;
  final VoidCallback? onFinished;

  /// The file could not be loaded or played. Called just before [onFinished],
  /// so a caller can show something else (a gift falls back to its emoji).
  final VoidCallback? onError;

  /// Playback has begun. [expected] is how long this one pass will take at the chosen [speed], when the
  /// file says (a one-shot effect uses it to know when to give up waiting for [onFinished]).
  final void Function(Duration? expected)? onPlaying;

  /// 1 = the file's own speed; 0.75 plays it a quarter slower. Applies to SVGA, MP4 and GIF / WebP.
  final double speed;

  /// Mute the sound inside the file (an MP4's or an SVGA's own audio). Used when the panel attached a
  /// separate sound to the effect, so the two don't play over each other.
  final bool silenceEmbeddedAudio;
  final Widget? fallback;

  /// Injectable for tests; defaults to downloading (and caching) the file.
  final SvgaLoader? svgaLoader;
  final ImageBytesLoader? imageLoader;

  @override
  Widget build(BuildContext context) {
    final blank = fallback ?? const SizedBox.shrink();
    final kind = mediaKindFor(url);
    final media = switch (kind) {
      MediaKind.svga => _SvgaMedia(
          url: url,
          fit: fit,
          loop: loop,
          loopFrom: loopFrom,
          animate: animate,
          onFinished: onFinished,
          onError: onError,
          onPlaying: onPlaying,
          speed: speed,
          silence: silenceEmbeddedAudio,
          fallback: blank,
          loader: svgaLoader ?? SVGAParser.shared.decodeFromURL,
        ),
      MediaKind.video => _VideoMedia(
          key: ValueKey(url),
          url: url,
          fit: fit,
          loop: loop,
          muted: muted || silenceEmbeddedAudio,
          still: !animate,
          onFinished: onFinished,
          onError: onError,
          onPlaying: onPlaying,
          speed: speed,
          fallback: blank,
        ),
      MediaKind.animatedImage => _AnimatedImageMedia(
          key: ValueKey(url),
          url: url,
          fit: fit,
          loop: loop,
          animate: animate,
          onFinished: onFinished,
          onError: onError,
          onPlaying: onPlaying,
          speed: speed,
          fallback: blank,
          loader: imageLoader ?? _downloadImageBytes,
        ),
      MediaKind.svg => _SvgMedia(
          key: ValueKey(url),
          url: url,
          fit: fit,
          onFinished: onFinished,
          onError: onError,
          onPlaying: onPlaying,
          fallback: blank,
          loader: imageLoader ?? _downloadImageBytes,
        ),
      MediaKind.image => Image(
          // kept on the phone after the first download
          image: DiskCachedNetworkImage(url),
          fit: fit,
          gaplessPlayback: true,
          // the fallback until the first frame is decoded (loadingBuilder only reports progress for NetworkImage, so a picture from the file cache showed nothing
          // at all while it loaded)
          frameBuilder: (_, child, frame, syncLoaded) => frame == null && !syncLoaded ? blank : child,
          loadingBuilder: (_, child, progress) =>
              progress == null ? child : blank,
          errorBuilder: (_, _, _) {
            if (onError != null || onFinished != null) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                onError?.call();
                onFinished?.call();
              });
            }
            return blank;
          },
        ),
    };
    // An animated picture (SVGA, MP4, GIF / WebP) repaints on every display refresh. Without its own layer each one drags everything
    // around it into the same repaint (all seats, names, the room), which is what made rooms with several animated frames lag.
    return (kind == MediaKind.image || kind == MediaKind.svg || !animate) ? media : RepaintBoundary(child: media);
  }
}

class _SvgaMedia extends StatefulWidget {
  const _SvgaMedia({
    required this.url,
    required this.fit,
    required this.loop,
    required this.loopFrom,
    required this.animate,
    required this.onFinished,
    required this.onError,
    required this.onPlaying,
    required this.speed,
    required this.silence,
    required this.fallback,
    required this.loader,
  });
  final String url;
  final BoxFit fit;
  final bool loop;
  final double loopFrom;
  final bool animate;
  final VoidCallback? onFinished;
  final VoidCallback? onError;
  final void Function(Duration? expected)? onPlaying;
  final double speed;
  final bool silence;
  final Widget fallback;
  final SvgaLoader loader;

  @override
  State<_SvgaMedia> createState() => _SvgaMediaState();
}

class _SvgaMediaState extends State<_SvgaMedia>
    with SingleTickerProviderStateMixin {
  late final SVGAAnimationController _ctl;
  bool _ready = false;
  bool _failed = false;
  bool _finished = false;
  int _generation = 0; // a slow load for an old url must not replace a newer one

  @override
  void initState() {
    super.initState();
    // Created here, not lazily: a lazy controller would first be built inside
    // dispose() when the file failed before ever touching it.
    _ctl = SVGAAnimationController(vsync: this);
    _load();
  }

  @override
  void didUpdateWidget(_SvgaMedia old) {
    super.didUpdateWidget(old);
    if (old.url != widget.url) {
      _finished = false;
      _ready = false;
      _failed = false;
      _load();
    }
  }

  Future<void> _load() async {
    final generation = ++_generation;
    try {
      final movie = await widget.loader(widget.url);
      if (!mounted || generation != _generation) {
        // a movie from the shared cache (autorelease false) belongs to the cache: only a movie nobody else holds is freed here
        if (!mounted && movie.autorelease) movie.dispose();
        return;
      }
      _ctl.videoItem = movie;
      if (widget.silence) _ctl.muted = true;
      // the controller's duration is the file's own; stretch it for a slower (or faster) play
      final own = _ctl.duration;
      if (own != null && own > Duration.zero && widget.speed != 1 && widget.speed > 0) {
        _ctl.duration = Duration(microseconds: (own.inMicroseconds / widget.speed).round());
      }
      setState(() => _ready = true);
      if (!widget.animate) return; // first frame only
      if (widget.loop) {
        _startLooping();
      } else {
        final total = _ctl.duration;
        widget.onPlaying?.call(total == null || total == Duration.zero ? null : total);
        _ctl.forward().whenComplete(_done);
      }
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() => _failed = true);
      widget.onError?.call();
      _done(); // a one-shot effect must never wait forever on a bad file
    }
  }

  /// Repeats forever. With [_SvgaMedia.loopFrom] it plays up to the end once, then repeats only the part from there on. (It stops a hair
  /// short of the end: a finished SVGA clears itself, which would blink the picture before the repeat took over.)
  void _startLooping() {
    final from = widget.loopFrom;
    final own = _ctl.duration;
    if (from <= 0 || from >= 1 || own == null || own <= Duration.zero) {
      _ctl.repeat();
      return;
    }
    _ctl.animateTo(0.999, duration: own).whenComplete(() {
      if (!mounted) return;
      final period = Duration(microseconds: (own.inMicroseconds * (1 - from)).round());
      _ctl.repeat(min: from, max: 1.0, period: period);
    });
  }

  void _done() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || !_ready) return widget.fallback;
    // a finished SVGA clears itself by default; one that plays once and then repeats its steady part must not, or the repeat has nothing to draw
    return SVGAImage(_ctl, fit: widget.fit, clearsAfterStop: !(widget.loop && widget.loopFrom > 0));
  }
}

class _VideoMedia extends StatefulWidget {
  const _VideoMedia({
    super.key,
    required this.url,
    required this.fit,
    required this.loop,
    required this.muted,
    required this.still,
    required this.onFinished,
    required this.onError,
    required this.onPlaying,
    required this.speed,
    required this.fallback,
  });
  final String url;
  final BoxFit fit;
  final bool loop;
  final bool muted;
  final void Function(Duration? expected)? onPlaying;
  final double speed;

  /// A thumbnail: show the first frame, paused.
  final bool still;
  final VoidCallback? onFinished;
  final VoidCallback? onError;
  final Widget fallback;

  @override
  State<_VideoMedia> createState() => _VideoMediaState();
}

class _VideoMediaState extends State<_VideoMedia> {
  /// Video decoders are scarce (a cheap phone has two to four, and the live's own video takes one), so only this many
  /// still thumbnails are held at once; the rest show their fallback. It was 6: a gift sheet with several MP4 gifts took every decoder a cheap phone has
  /// and then released them all together on close (the Play Console `VideoPlayer.dispose` freezes, 2026-11-16).
  static const _maxStills = 2;
  static int _activeStills = 0;

  VideoPlayerController? _c;
  bool _ready = false;
  bool _failed = false;
  bool _finished = false;
  bool _holdsStill = false;
  bool _initFailed = false; // initialize() threw: no player exists on the phone, so its release need not be waited for (VideoPlayerDisposer)

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    // a phone whose last run ended with a video player open plays no MP4 effects on this app build (VideoEffectGuard): the gift's picture / emoji stands in
    if (!VideoEffectGuard.instance.allowed) {
      _failed = true;
      if (!widget.still) {
        // not straight from initState: the parent must not be told to rebuild while it is building
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          widget.onError?.call();
          _done();
        });
      }
      return;
    }
    if (widget.still) {
      if (_activeStills >= _maxStills) {
        setState(() => _failed = true); // fallback shows; not an error
        return;
      }
      _activeStills++;
      _holdsStill = true;
    }
    // A one-shot effect plays from the stored copy when there is one (instant start, no stalls), and
    // otherwise streams while a copy is fetched for next time. Thumbnails and loops always stream.
    File? stored;
    final oneShot = !widget.still && !widget.loop;
    if (oneShot) {
      stored = await EffectFileCache.instance.cached(widget.url);
      if (stored == null) EffectFileCache.instance.prefetch(widget.url);
      if (!mounted) return;
    }
    final options = VideoPlayerOptions(mixWithOthers: true);
    final c = stored != null
        ? VideoPlayerController.file(stored, videoPlayerOptions: options)
        : VideoPlayerController.networkUrl(Uri.parse(widget.url), videoPlayerOptions: options);
    _c = c;
    VideoEffectGuard.instance.begin(); // a player now exists; the note is cleared when it has really been released (dispose)
    try {
      await c.initialize();
      if (!mounted) return;
      if (widget.still) {
        await c.setVolume(0);
        await c.seekTo(Duration.zero);
        if (mounted) setState(() => _ready = true);
        return;
      }
      await c.setLooping(widget.loop);
      await c.setVolume(widget.muted ? 0 : 1);
      if (widget.speed != 1 && widget.speed > 0) await c.setPlaybackSpeed(widget.speed);
      c.addListener(_watchEnd);
      await c.play();
      if (mounted) setState(() => _ready = true);
      if (!widget.loop && mounted) {
        final own = c.value.duration;
        widget.onPlaying?.call(
          own > Duration.zero ? Duration(microseconds: (own.inMicroseconds / widget.speed).round()) : null,
        );
      }
    } catch (_) {
      _initFailed = !(_c?.value.isInitialized ?? false);
      if (!mounted) return;
      setState(() => _failed = true);
      widget.onError?.call();
      _done();
    }
  }

  void _watchEnd() {
    final v = _c?.value;
    if (v == null || widget.loop || _finished) return;
    if (v.isInitialized && v.duration > Duration.zero && v.position >= v.duration) {
      _done();
    }
  }

  void _done() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    if (_holdsStill) _activeStills--;
    final c = _c;
    c?.removeListener(_watchEnd);
    // one release at a time, after this frame (see VideoPlayerDisposer); the guard's note is cleared only once the decoder is free
    if (c != null) VideoPlayerDisposer.release(c, done: VideoEffectGuard.instance.end, wait: !_initFailed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    if (_failed || !_ready || c == null) return widget.fallback;
    final size = c.value.size;
    return ClipRect(
      child: FittedBox(
        fit: widget.fit,
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: VideoPlayer(c),
        ),
      ),
    );
  }
}


final Map<String, Uint8List> _imageBytesCache = {};

Future<Uint8List> _downloadImageBytes(String url) async {
  final cached = _imageBytesCache[url];
  if (cached != null) return cached;
  // from the phone's storage when it is there (downloaded and kept the first time); straight from the network only when that fails
  Uint8List bytes;
  final stored = await imageFileCache.cached(url) ?? await imageFileCache.fetch(url);
  if (stored != null) {
    bytes = await stored.readAsBytes();
  } else {
    final data = await NetworkAssetBundle(Uri.parse(url)).load('');
    bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
  if (_imageBytesCache.length >= 24) {
    _imageBytesCache.remove(_imageBytesCache.keys.first);
  }
  return _imageBytesCache[url] = bytes;
}

/// A plain SVG picture (a vector drawing, not an SVGA animation): read once (kept on the phone like every other picture) and drawn at any size. It is a still, like a
/// PNG: a one-shot effect that is an SVG gets no "finished" from here (the caller's still timer ends it, see room_effect.dart). A file that is not a readable SVG shows the
/// [fallback] and reports [onError] like any other broken file. Scripts and links inside an SVG are never run.
class _SvgMedia extends StatefulWidget {
  const _SvgMedia({
    super.key,
    required this.url,
    required this.fit,
    required this.onFinished,
    required this.onError,
    required this.onPlaying,
    required this.fallback,
    required this.loader,
  });
  final String url;
  final BoxFit fit;
  final VoidCallback? onFinished;
  final VoidCallback? onError;
  final void Function(Duration? expected)? onPlaying;
  final Widget fallback;
  final ImageBytesLoader loader;

  @override
  State<_SvgMedia> createState() => _SvgMediaState();
}

class _SvgMediaState extends State<_SvgMedia> {
  Uint8List? _bytes;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.loader(widget.url);
      if (!mounted) return;
      if (bytes.isEmpty) throw const FormatException('empty file');
      setState(() => _bytes = bytes);
    } catch (_) {
      _fail();
    }
  }

  void _fail() {
    if (!mounted || _failed) return;
    setState(() => _failed = true);
    widget.onError?.call();
    widget.onFinished?.call();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (_failed || bytes == null) return widget.fallback;
    return SvgPicture.memory(
      bytes,
      fit: widget.fit,
      placeholderBuilder: (_) => widget.fallback,
      // a file that is not an SVG (an error page, a half download) is a failed picture, not a red box
      errorBuilder: (_, _, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _fail());
        return widget.fallback;
      },
    );
  }
}

/// Plays an animated GIF / WebP at the right speed (see [normalizedFrameDelay]).
class _AnimatedImageMedia extends StatefulWidget {
  const _AnimatedImageMedia({
    super.key,
    required this.url,
    required this.fit,
    required this.loop,
    required this.animate,
    required this.onFinished,
    required this.onError,
    required this.onPlaying,
    required this.speed,
    required this.fallback,
    required this.loader,
  });
  final String url;
  final BoxFit fit;
  final bool loop;
  final bool animate;
  final VoidCallback? onFinished;
  final VoidCallback? onError;
  final void Function(Duration? expected)? onPlaying;
  final double speed;
  final Widget fallback;
  final ImageBytesLoader loader;

  @override
  State<_AnimatedImageMedia> createState() => _AnimatedImageMediaState();
}

class _AnimatedImageMediaState extends State<_AnimatedImageMedia> {
  ui.Codec? _codec;
  ui.Image? _image;
  Timer? _timer;
  bool _failed = false;
  bool _finished = false;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bytes = await widget.loader(widget.url);
      final codec = await ui.instantiateImageCodec(bytes);
      if (!mounted) {
        codec.dispose();
        return;
      }
      _codec = codec;
      await _nextFrame();
    } catch (_) {
      if (!mounted) return;
      setState(() => _failed = true);
      widget.onError?.call();
      _done();
    }
  }

  Future<void> _nextFrame() async {
    final codec = _codec;
    if (codec == null || !mounted) return;
    final frame = await codec.getNextFrame();
    if (!mounted) {
      frame.image.dispose();
      return;
    }
    final old = _image;
    setState(() => _image = frame.image);
    old?.dispose();
    _shown++;

    if (_shown == 1 && widget.animate && !widget.loop) {
      // the first frame's delay stands in for the rest: enough to size the wait for a long GIF
      final per = normalizedFrameDelay(frame.duration);
      widget.onPlaying?.call(
        Duration(microseconds: (per.inMicroseconds * codec.frameCount / (widget.speed > 0 ? widget.speed : 1)).round()),
      );
    }
    final single = codec.frameCount <= 1;
    final passDone = _shown >= codec.frameCount;
    if (!widget.animate || single) {
      if (!widget.loop || single) _done();
      return;
    }
    if (passDone && !widget.loop) {
      _done();
      return;
    }
    final delay = normalizedFrameDelay(frame.duration);
    _timer = Timer(
      widget.speed > 0 && widget.speed != 1
          ? Duration(microseconds: (delay.inMicroseconds / widget.speed).round())
          : delay,
      _nextFrame,
    );
  }

  void _done() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _image?.dispose();
    _codec?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (_failed || image == null) return widget.fallback;
    return RawImage(image: image, fit: widget.fit);
  }
}
