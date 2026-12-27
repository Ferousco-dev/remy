/// Pixel art and timing maths for the Overdrive banner. No Flutter imports, so
/// it tests fast. overdrive_banner.dart draws what these functions describe.
library;

import 'dart:math' as math;

/// One character per pixel. "." is see-through.
const palette = <String, int>{
  'B': 0xFFE8E2F6, // pan body
  'O': 0xFF9C8FC4, // pan outline and shade
  'E': 0xFF17112A, // eyes, guitar sound hole
  'R': 0xFFFF6B5B, // a dab of sauce on the rim
  'G': 0xFFF4B63F, // guitar body
  'N': 0xFF7A5B2E, // guitar neck
  'S': 0xFFFFF3C4, // strings
};

const spriteOutline = 0xFF17112A;
const noteDotColor = 0xFFF6C343;
const noteGlyphColor = 0xFFC9B8FF;
const gridColor = 0xFFD9D0F5;

const spriteW = 15;
const spriteH = 12;

/// Screen px per sprite pixel.
const spritePx = 3.0;
const bodyLeft = 3;
const bodyRight = 13;
const bodyTop = 2;
const bodyBottom = 11;

const _lid = ['.....OO.....', '..OOOOOOOO..', 'OOOOOOOOOORO'];
const _panTop = '...BBBBBBBBBR';
const _panHandle = 'OOOBBBBBBBBBO';
const _panPlain = '...BBBBBBBBBO';
const _panBase = '....OOOOOOOO.';
const _panLegs = '....OO....OO.';

const _guitar = [
  '............S',
  '...........NN',
  '.GG.....NNN..',
  'GGGGSSNN.....',
  'GGEGG........',
  '.GGG.........',
];
const _guitarHit = [
  '............S',
  '...........NN',
  '.GG.S...NNN..',
  'GGGSSSNN.....',
  'GGEGGS.......',
  '.GGG.........',
];
const _guitarRing = [
  '............S',
  '...........NN',
  '.GG..S..NNN..',
  'GGGGSSNN.....',
  'GGEGG.S......',
  '.GGG.........',
];

void _stamp(List<List<String>> cells, List<String> map, int x, int y) {
  for (var j = 0; j < map.length; j++) {
    final gy = y + j;
    if (gy < 0 || gy >= spriteH) continue;
    for (var i = 0; i < map[j].length; i++) {
      final gx = x + i;
      if (map[j][i] != '.' && gx >= 0 && gx < spriteW) {
        cells[gy][gx] = map[j][i];
      }
    }
  }
}

List<String> _frame({
  bool squash = false,
  int lidLift = 0,
  int look = 0,
  ({int dx, int dy, List<String> map, bool behind})? guitar,
}) {
  final cells = List.generate(spriteH, (_) => List.filled(spriteW, '.'));
  void drawGuitar() => _stamp(cells, guitar!.map, 2 + guitar.dx, 5 + guitar.dy);
  if (guitar != null && guitar.behind) drawGuitar();

  final eyes = _panTop.split('');
  eyes[6 + look] = 'E';
  eyes[9 + look] = 'E';
  final body = [eyes.join(), _panHandle, _panPlain, if (!squash) _panPlain];
  final top = 9 - body.length;
  _stamp(cells, [_panLegs], 0, 10);
  _stamp(cells, [_panBase], 0, 9);
  _stamp(cells, body, 0, top);
  _stamp(cells, _lid, 2, top - 3 - lidLift);

  if (guitar != null && !guitar.behind) drawGuitar();
  return List.unmodifiable(cells.map((row) => row.join()));
}

enum MascotFrame {
  idleA,
  idleB,
  pull1,
  pull2,
  pull3,
  hold,
  strumUp,
  strumHit,
  strumRing,
}

/// Every mascot frame as [spriteH] strings of [spriteW] characters.
final Map<MascotFrame, List<String>> mascotFrames = Map.unmodifiable({
  MascotFrame.idleA: _frame(),
  MascotFrame.idleB: _frame(squash: true),
  // The lid hops and the eyes glance right as the guitar swings round.
  MascotFrame.pull1: _frame(
    lidLift: 1,
    look: 1,
    guitar: (dx: 3, dy: -1, map: _guitar, behind: true),
  ),
  MascotFrame.pull2: _frame(
    lidLift: 1,
    look: 1,
    guitar: (dx: 2, dy: -1, map: _guitar, behind: false),
  ),
  MascotFrame.pull3: _frame(
    guitar: (dx: 1, dy: 0, map: _guitar, behind: false),
  ),
  // Holding the guitar still. Also the reduced motion frame.
  MascotFrame.hold: _frame(guitar: (dx: 0, dy: 0, map: _guitar, behind: false)),
  MascotFrame.strumUp: _frame(
    guitar: (dx: 0, dy: -1, map: _guitar, behind: false),
  ),
  MascotFrame.strumHit: _frame(
    lidLift: 1,
    guitar: (dx: 0, dy: 1, map: _guitarHit, behind: false),
  ),
  MascotFrame.strumRing: _frame(
    guitar: (dx: 0, dy: 0, map: _guitarRing, behind: false),
  ),
});

enum NoteGlyph { eighth, beamed }

const noteGlyphs = <NoteGlyph, List<String>>{
  NoteGlyph.eighth: ['..X..', '..XX.', '..X.X', '..X..', 'XXX..', 'XX...'],
  NoteGlyph.beamed: ['..XXXXX', '..X...X', '..X...X', 'XXX.XXX', 'XX..XX.'],
};

// ---------------------------------------------------------------------------
// Timeline. Times are ms since the banner switched on.
// ---------------------------------------------------------------------------

abstract final class BannerTiming {
  static const fillMs = 200.0;
  static const leaveMs = 150.0;
  static const guitarAtMs = 500.0;
  static const pullFrameMs = 50.0;
  static const strumFromMs = 650.0;

  /// Where the clock starts when the banner shows already playing.
  static const settledStartMs = 650.0;
  static const preRollStrumsMs = [750.0, 1000.0];
  static const firstPulseMs = 1250.0;
  static const periodMs = 5200.0;
  static const patternMs = [
    0.0,
    800,
    1500,
    1850,
    2000,
    2350,
    2550,
    2700,
    2900,
    3550,
    3900,
    4500,
  ];
  static const hitMs = 90.0;
  static const ringMs = 190.0;
  static const windUpMs = 80.0;
}

const _perCycle = 12;

/// Start time of grid pulse [k]; pulse 0 is the first.
double pulseTime(int k) {
  final cycle = k ~/ _perCycle;
  return BannerTiming.firstPulseMs +
      cycle * BannerTiming.periodMs +
      BannerTiming.patternMs[k - cycle * _perCycle];
}

typedef Beat = ({int index, double time});

/// Grid pulses that start in [fromMs, toMs], oldest first.
List<Beat> pulsesBetween(double fromMs, double toMs) {
  final out = <Beat>[];
  if (toMs < BannerTiming.firstPulseMs || toMs < fromMs) return out;
  final startCycle = math.max(
    0,
    ((fromMs - BannerTiming.firstPulseMs) / BannerTiming.periodMs).floor(),
  );
  for (var k = startCycle * _perCycle; ; k++) {
    final time = pulseTime(k);
    if (time > toMs) break;
    if (time >= fromMs) out.add((index: k, time: time));
  }
  return out;
}

/// Strums in [fromMs, toMs]: two light ones first, then one on every pulse.
List<Beat> strumsBetween(double fromMs, double toMs) {
  const pre = BannerTiming.preRollStrumsMs;
  return [
    for (var k = 0; k < pre.length; k++)
      if (pre[k] >= fromMs && pre[k] <= toMs) (index: k, time: pre[k]),
    for (final p in pulsesBetween(fromMs, toMs))
      (index: p.index + pre.length, time: p.time),
  ];
}

({double? last, double next}) strumAround(double tMs) {
  double? last;
  for (final time in BannerTiming.preRollStrumsMs) {
    if (time <= tMs) {
      last = time;
    } else {
      return (last: last, next: time);
    }
  }
  if (tMs < BannerTiming.firstPulseMs) {
    return (last: last, next: BannerTiming.firstPulseMs);
  }
  var k =
      ((tMs - BannerTiming.firstPulseMs) / BannerTiming.periodMs).floor() *
      _perCycle;
  while (pulseTime(k + 1) <= tMs) {
    k++;
  }
  return (last: pulseTime(k), next: pulseTime(k + 1));
}

MascotFrame mascotFrameAt(double tMs) {
  if (tMs < BannerTiming.guitarAtMs) {
    return (math.max(0, tMs) / 250).floor().isEven
        ? MascotFrame.idleA
        : MascotFrame.idleB;
  }
  if (tMs < BannerTiming.strumFromMs) {
    final i = ((tMs - BannerTiming.guitarAtMs) / BannerTiming.pullFrameMs)
        .floor();
    return i <= 0
        ? MascotFrame.pull1
        : (i == 1 ? MascotFrame.pull2 : MascotFrame.pull3);
  }
  final around = strumAround(tMs);
  final last = around.last;
  if (last != null && tMs - last < BannerTiming.hitMs) {
    return MascotFrame.strumHit;
  }
  if (last != null && tMs - last < BannerTiming.ringMs) {
    return MascotFrame.strumRing;
  }
  if (around.next - tMs < BannerTiming.windUpMs) return MascotFrame.strumUp;
  return MascotFrame.hold;
}

// ---------------------------------------------------------------------------
// Grid pulse: 3.5 px cells with a 1 px gap, anchored to the row's right edge.
// Each pulse is a blocky blob that grows out from the mascot and fades.
// ---------------------------------------------------------------------------

abstract final class BannerGrid {
  static const pitch = 4.5;
  static const cell = 3.5;
  static const frontPxPerMs = 0.48;
  static const stepCells = 3;
  static const verticalWeight = 1.35;
  static const decayMs = 300.0;
  static const trailMs = 650.0;
  static const mascotRightInset = 25.0;
  static const mascotBodyWidth = (bodyRight - bodyLeft) * spritePx;
}

class GridGeometry {
  GridGeometry(this.width, this.height)
    : cols = math.max(0, ((width + 1) / BannerGrid.pitch).ceil()),
      rows = math.max(0, ((height + 1) / BannerGrid.pitch).ceil()),
      centerX =
          width - BannerGrid.mascotRightInset - BannerGrid.mascotBodyWidth / 2,
      centerY = height / 2;

  final double width;
  final double height;
  final int cols;
  final int rows;
  final double centerX;
  final double centerY;

  /// Left edge of a column. Negative for a part-hidden first column.
  double cellX(int col) =>
      width - (cols - 1 - col) * BannerGrid.pitch - BannerGrid.cell;
  double cellY(int row) => row * BannerGrid.pitch;

  /// Distance from the mascot to a cell, in cells. Up and down count for more.
  double distance(int col, int row) {
    final dx = (cellX(col) + BannerGrid.cell / 2 - centerX) / BannerGrid.pitch;
    final dy =
        (cellY(row) + BannerGrid.cell / 2 - centerY) /
        BannerGrid.pitch *
        BannerGrid.verticalWeight;
    return math.sqrt(dx * dx + dy * dy);
  }

  /// 0 for the top three rows, 2 for the bottom three, 1 between.
  int band(int row) => row < 3 ? 0 : (row >= rows - 3 ? 2 : 1);

  /// Blocks of six columns, counted out from the mascot.
  int segment(int col) =>
      ((cellX(col) + BannerGrid.cell / 2 - centerX).abs() /
              BannerGrid.pitch /
              6)
          .floor();

  /// How far back a pulse can still light a cell.
  double get windowMs {
    final far =
        math.sqrt(cols * cols + math.pow(rows * BannerGrid.verticalWeight, 2)) +
        6;
    return far * BannerGrid.pitch / BannerGrid.frontPxPerMs +
        BannerGrid.decayMs +
        BannerGrid.trailMs;
  }
}

const _mask = 0xFFFFFFFF;
int _imul(int a, int b) => ((a & _mask) * (b & _mask)) & _mask;

/// A fixed scramble to 0..1, so every pulse looks the same on every run.
double hash01(int a, int b) {
  var h = _imul(a ^ 0x9e3779b9, 0x85ebca6b) ^ _imul(b + 0x632be5ab, 0xc2b2ae35);
  h ^= h >>> 15;
  h = _imul(h, 0x2c1b3c6d);
  h ^= h >>> 12;
  h = _imul(h, 0x297a2d39);
  h ^= h >>> 15;
  return (h & _mask) / 4294967296;
}

/// Extra distance that gives each pulse its own shape. Middle rows lead.
double pulseWobble(int pulseIndex, int band, int segment) {
  final lag = band == 1 ? 0.0 : 1 + 2 * hash01(pulseIndex * 3 + band, 7);
  return lag + 1.4 * hash01(pulseIndex * 37 + segment * 5 + band, 13);
}

/// When the front reaches a cell, in ms after the pulse starts.
double frontDelayMs(double distanceCells, double wobbleCells) {
  final d = math.max(0.0, distanceCells + wobbleCells);
  final snapped = d < 0.75
      ? 0
      : (d / BannerGrid.stepCells).ceil() * BannerGrid.stepCells;
  return snapped * BannerGrid.pitch / BannerGrid.frontPxPerMs;
}

double pulsePeak(double distanceCells) =>
    0.12 + 0.63 * math.exp(-distanceCells / 30);

/// Brightness of one pulse at a cell, [ageMs] after its front got there.
double pulseContribution(double distanceCells, double ageMs) {
  if (ageMs < 0) return 0;
  final peak = pulsePeak(distanceCells);
  final trail = 0.08 + 0.07 * (peak - 0.12) / 0.63;
  if (ageMs < BannerGrid.decayMs) {
    final k = 1 - ageMs / BannerGrid.decayMs;
    return trail + (peak - trail) * k * k;
  }
  final f = 1 - (ageMs - BannerGrid.decayMs) / BannerGrid.trailMs;
  return f > 0 ? trail * f : 0;
}

/// Brightness (0..1) of a grid cell at a moment on the banner clock.
double cellIntensity(GridGeometry geo, int col, int row, double tMs) {
  final dist = geo.distance(col, row);
  var a = 0.0;
  for (final p in pulsesBetween(tMs - geo.windowMs, tMs)) {
    final age =
        tMs -
        p.time -
        frontDelayMs(
          dist,
          pulseWobble(p.index, geo.band(row), geo.segment(col)),
        );
    a = math.max(a, pulseContribution(dist, age));
  }
  return a;
}

// ---------------------------------------------------------------------------
// Notes: small dots, and now and then a note sign, float up on every strum.
// Positions are screen px from the top left of the mascot frame.
// ---------------------------------------------------------------------------

class Particle {
  const Particle({
    required this.x,
    required this.y,
    required this.size,
    required this.alpha,
    this.glyph,
  });

  final double x;
  final double y;
  final double size;
  final double alpha;

  /// Null for a plain dot.
  final NoteGlyph? glyph;
}

double _fade(double p, double holdUntil) =>
    p < holdUntil ? 1 : math.max(0, 1 - (p - holdUntil) / (1 - holdUntil));

List<Particle> particlesAt(double tMs) {
  final out = <Particle>[];
  for (final s in strumsBetween(tMs - 1000, tMs)) {
    final k = s.index;
    final count =
        1 + (hash01(k, 1) < 0.7 ? 1 : 0) + (hash01(k, 2) < 0.2 ? 1 : 0);
    for (var i = 0; i < count; i++) {
      final life = 520 + 240 * hash01(k, 20 + i);
      final age = tMs - s.time - 70 * hash01(k, 10 + i);
      if (age < 0 || age >= life) continue;
      final fromLid = hash01(k, 30 + i) < 0.3;
      final ox = fromLid
          ? 21 + 6 * hash01(k, 40 + i)
          : 38 + 7 * hash01(k, 40 + i);
      final oy = fromLid
          ? 4 + 2 * hash01(k, 50 + i)
          : 10 + 6 * hash01(k, 50 + i);
      final vx = (fromLid ? 10 : 14) + 12 * hash01(k, 60 + i);
      final vy = fromLid
          ? -(6 + 5 * hash01(k, 70 + i))
          : -(12 + 10 * hash01(k, 70 + i));
      final sec = age / 1000;
      out.add(
        Particle(
          x: ox + vx * sec,
          y: oy + vy * sec,
          size: hash01(k, 80 + i) < 0.5 ? 2 : 3,
          alpha: _fade(age / life, 0.45),
        ),
      );
    }
    if (hash01(k, 90) < 0.3) {
      final age = tMs - s.time - 40;
      if (age >= 0 && age < 900) {
        final sec = age / 1000;
        out.add(
          Particle(
            glyph: hash01(k, 91) < 0.6 ? NoteGlyph.eighth : NoteGlyph.beamed,
            x: 44 + 3 * hash01(k, 92) + (6 + 4 * hash01(k, 93)) * sec,
            y: 11 + 4 * hash01(k, 94) - (11 + 5 * hash01(k, 95)) * sec,
            size: 1.5,
            alpha: _fade(age / 900, 0.4),
          ),
        );
      }
    }
  }
  return out;
}
