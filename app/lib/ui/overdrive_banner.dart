import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'overdrive_art.dart';
import 'tokens.dart';

enum BannerPhase { off, entering, on, leaving }

/// The Overdrive row's backdrop: a dark fill, a soft glow, a pixel grid that
/// pulses on each strum, floating notes and the little pan with its guitar.
/// One frame loop, which stops whenever the banner is off or motion is reduced.
class OverdriveBanner extends StatefulWidget {
  const OverdriveBanner({
    super.key,
    required this.active,
    required this.instant,
  });

  /// Overdrive is the chosen level and its row is on screen.
  final bool active;

  /// Read when the banner switches on: show it already playing, with no entry.
  final bool instant;

  @override
  State<OverdriveBanner> createState() => OverdriveBannerState();
}

class OverdriveBannerState extends State<OverdriveBanner>
    with SingleTickerProviderStateMixin {
  static const _fillEase = Cubic(0.22, 0.61, 0.36, 1);

  /// A stalled frame never moves the clock by more than this.
  static const _maxStepMs = 250.0;

  late final Ticker _ticker;
  final _repaint = ValueNotifier<int>(0);

  BannerPhase _phase = BannerPhase.off;
  double _clock = 0;
  double _env = 0;
  ({double from, double to, double elapsed, double duration})? _tween;
  Duration _last = Duration.zero;
  bool _reduce = false;

  BannerPhase get phase => _phase;
  bool get isLooping => _ticker.isActive;
  double get clockMs => _clock;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context);
    _apply();
  }

  @override
  void didUpdateWidget(OverdriveBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _apply();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _start() {
    if (_ticker.isActive || _reduce || _phase == BannerPhase.off) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _finishOff() {
    _ticker.stop();
    _tween = null;
    _env = 0;
    _phase = BannerPhase.off;
    _repaint.value++;
  }

  void _apply() {
    if (_reduce) {
      // No loop at all: swap straight to the end state and hold one frame.
      _ticker.stop();
      _tween = null;
      if (widget.active) {
        if (_phase == BannerPhase.off) _clock = BannerTiming.settledStartMs;
        _env = 1;
        _phase = BannerPhase.on;
        _repaint.value++;
      } else {
        _finishOff();
      }
      return;
    }
    if (widget.active) {
      if (_phase == BannerPhase.off) {
        if (widget.instant) {
          _clock = BannerTiming.settledStartMs;
          _env = 1;
          _tween = null;
          _phase = BannerPhase.on;
        } else {
          _clock = 0;
          _env = 0;
          _tween = (from: 0, to: 1, elapsed: 0, duration: BannerTiming.fillMs);
          _phase = BannerPhase.entering;
        }
      } else if (_phase == BannerPhase.leaving) {
        // Turn round from wherever the fade got to.
        _tween = (
          from: _env,
          to: 1,
          elapsed: 0,
          duration: math.max(16, BannerTiming.fillMs * (1 - _env)),
        );
        _phase = BannerPhase.entering;
      }
      _repaint.value++;
      _start();
      return;
    }
    if (_phase == BannerPhase.off) return;
    if (_phase != BannerPhase.leaving) {
      _tween = (from: _env, to: 0, elapsed: 0, duration: BannerTiming.leaveMs);
      _phase = BannerPhase.leaving;
    }
    _start();
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1000).clamp(0.0, _maxStepMs);
    _last = elapsed;
    _clock += dt;
    final tween = _tween;
    if (tween != null) {
      final spent = tween.elapsed + dt;
      final p = math.min(1.0, spent / tween.duration);
      _env = tween.from + (tween.to - tween.from) * _fillEase.transform(p);
      if (p < 1) {
        _tween = (
          from: tween.from,
          to: tween.to,
          elapsed: spent,
          duration: tween.duration,
        );
      } else {
        _tween = null;
        _env = tween.to;
        if (tween.to <= 0) {
          _finishOff();
          return;
        }
        _phase = BannerPhase.on;
      }
    }
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: _BannerPainter(
              this,
              MediaQuery.devicePixelRatioOf(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything about the grid that only depends on the row's size, worked out
/// once. All positions are whole device pixels so each cell stays crisp.
class _Layout {
  _Layout(this.size, this.dpr) : geo = GridGeometry(size.width, size.height) {
    final n = geo.cols * geo.rows;
    rects = Float32List(n * 4);
    dist = Float32List(n);
    band = Uint8List(n);
    seg = Uint8List(n);
    var segments = 1;
    for (var row = 0; row < geo.rows; row++) {
      for (var col = 0; col < geo.cols; col++) {
        final i = row * geo.cols + col;
        final x0 = (geo.cellX(col) * dpr).roundToDouble();
        final y0 = (geo.cellY(row) * dpr).roundToDouble();
        rects[i * 4] = x0;
        rects[i * 4 + 1] = y0;
        rects[i * 4 + 2] = math.max(
          1,
          ((geo.cellX(col) + BannerGrid.cell) * dpr).roundToDouble() - x0,
        );
        rects[i * 4 + 3] = math.max(
          1,
          ((geo.cellY(row) + BannerGrid.cell) * dpr).roundToDouble() - y0,
        );
        dist[i] = geo.distance(col, row);
        band[i] = geo.band(row);
        seg[i] = math.min(255, geo.segment(col));
        segments = math.max(segments, seg[i] + 1);
      }
    }
    segCount = segments;
    windowMs = geo.windowMs;
    px = math.max(1, (spritePx * dpr).roundToDouble());
    outline = math.max(1, dpr.roundToDouble());
    spriteX =
        ((size.width - BannerGrid.mascotRightInset) * dpr).roundToDouble() -
        bodyRight * px;
    spriteY =
        (size.height / 2 * dpr).roundToDouble() -
        ((bodyTop + bodyBottom) / 2 * px).roundToDouble();
  }

  final Size size;
  final double dpr;
  final GridGeometry geo;
  late final Float32List rects;
  late final Float32List dist;
  late final Uint8List band;
  late final Uint8List seg;
  late final int segCount;
  late final double windowMs;

  /// One sprite pixel, the outline width and the mascot's corner, in device px.
  late final double px;
  late final double outline;
  late final double spriteX;
  late final double spriteY;
}

class _BannerPainter extends CustomPainter {
  _BannerPainter(this.state, this.dpr) : super(repaint: state._repaint);

  final OverdriveBannerState state;
  final double dpr;

  static _Layout? _cached;

  static const _fill = [
    RemyColors.bannerStart,
    RemyColors.bannerMidA,
    RemyColors.bannerMidB,
    RemyColors.bannerEnd,
    RemyColors.bannerTail,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final env = state._env;
    if (state._phase == BannerPhase.off || env <= 0.002 || size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [for (final c in _fill) c.withValues(alpha: env)],
          stops: const [0, 0.4, 0.65, 0.88, 1],
        ).createShader(rect),
    );

    // Soft glow behind the mascot, 76 by 64 px, 2 px in from the right.
    canvas.save();
    canvas.translate(size.width - 40, size.height / 2);
    canvas.scale(38, 32);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            RemyColors.bannerGlow.withValues(alpha: 0.28 * env),
            RemyColors.bannerGlow.withValues(alpha: 0.14 * env),
            RemyColors.bannerGlow.withValues(alpha: 0),
          ],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1)),
    );
    canvas.restore();

    var layout = _cached;
    if (layout == null || layout.size != size || layout.dpr != dpr) {
      layout = _cached = _Layout(size, dpr);
    }
    // From here on one unit is one device pixel.
    canvas.scale(1 / dpr);
    final still = state._reduce;
    final t = state._clock;
    if (!still) _grid(canvas, layout, t, env);
    _mascot(canvas, layout, still ? MascotFrame.hold : mascotFrameAt(t), env);
    if (!still) _notes(canvas, layout, t, env);
    canvas.restore();
  }

  Paint _flat(int argb, double alpha) => Paint()
    ..isAntiAlias = false
    ..color = Color(argb).withValues(alpha: alpha.clamp(0.0, 1.0));

  void _grid(Canvas canvas, _Layout l, double t, double env) {
    final pulses = pulsesBetween(t - l.windowMs, t);
    if (pulses.isEmpty) return;
    final segs = l.segCount;
    final wobble = Float32List(pulses.length * 3 * segs);
    for (var p = 0; p < pulses.length; p++) {
      for (var b = 0; b < 3; b++) {
        for (var s = 0; s < segs; s++) {
          wobble[(p * 3 + b) * segs + s] = pulseWobble(pulses[p].index, b, s);
        }
      }
    }
    final paint = _flat(gridColor, 1);
    for (var i = 0; i < l.dist.length; i++) {
      final d = l.dist[i];
      var a = 0.0;
      for (var p = 0; p < pulses.length; p++) {
        final age =
            t -
            pulses[p].time -
            frontDelayMs(d, wobble[(p * 3 + l.band[i]) * segs + l.seg[i]]);
        final v = pulseContribution(d, age);
        if (v > a) a = v;
      }
      a *= env;
      if (a < 0.01) continue;
      paint.color = const Color(gridColor).withValues(alpha: a);
      canvas.drawRect(
        Rect.fromLTWH(
          l.rects[i * 4],
          l.rects[i * 4 + 1],
          l.rects[i * 4 + 2],
          l.rects[i * 4 + 3],
        ),
        paint,
      );
    }
  }

  void _mascot(Canvas canvas, _Layout l, MascotFrame frame, double env) {
    final map = mascotFrames[frame]!;
    final o = l.outline;
    final bounds = Rect.fromLTWH(
      l.spriteX - o,
      l.spriteY - o,
      spriteW * l.px + o * 2,
      spriteH * l.px + o * 2,
    );
    // Fade the finished sprite as one piece, so the outline never shows through.
    final fading = env < 1;
    if (fading) {
      canvas.saveLayer(bounds, Paint()..color = Color.fromRGBO(0, 0, 0, env));
    }
    final dark = _flat(spriteOutline, 1);
    for (var y = 0; y < map.length; y++) {
      for (var x = 0; x < map[y].length; x++) {
        if (map[y][x] == '.') continue;
        canvas.drawRect(
          Rect.fromLTWH(
            l.spriteX - o + x * l.px,
            l.spriteY - o + y * l.px,
            l.px + o * 2,
            l.px + o * 2,
          ),
          dark,
        );
      }
    }
    for (var y = 0; y < map.length; y++) {
      for (var x = 0; x < map[y].length; x++) {
        final argb = palette[map[y][x]];
        if (argb == null) continue;
        canvas.drawRect(
          Rect.fromLTWH(l.spriteX + x * l.px, l.spriteY + y * l.px, l.px, l.px),
          _flat(argb, 1),
        );
      }
    }
    if (fading) canvas.restore();
  }

  void _notes(Canvas canvas, _Layout l, double t, double env) {
    final scale = l.px / spritePx;
    for (final p in particlesAt(t)) {
      final alpha = p.alpha * env;
      if (alpha < 0.02) continue;
      final x = l.spriteX + (p.x * scale).roundToDouble();
      final y = l.spriteY + (p.y * scale).roundToDouble();
      final glyph = p.glyph;
      if (glyph == null) {
        final s = math.max(1.0, (p.size * scale).roundToDouble());
        canvas.drawRect(Rect.fromLTWH(x, y, s, s), _flat(noteDotColor, alpha));
        continue;
      }
      final px = math.max(1.0, (p.size * scale).floorToDouble());
      final paint = _flat(noteGlyphColor, alpha);
      final map = noteGlyphs[glyph]!;
      for (var gy = 0; gy < map.length; gy++) {
        for (var gx = 0; gx < map[gy].length; gx++) {
          if (map[gy][gx] == 'X') {
            canvas.drawRect(
              Rect.fromLTWH(x + gx * px, y + gy * px, px, px),
              paint,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(_BannerPainter old) =>
      old.state != state || old.dpr != dpr;
}
