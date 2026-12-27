// Icon shapes from the Hugeicons free set, stroke rounded (MIT, hugeicons.com).
import 'package:flutter/widgets.dart';

class RemyIconData {
  const RemyIconData(this.paths);

  final List<String> paths;
}

abstract final class RemyIcons {
  static const arrowLeft = RemyIconData([
    'M15 6C15 6 9.00001 10.4189 9 12C8.99999 13.5812 15 18 15 18',
  ]);
  static const arrowRight = RemyIconData([
    'M9.00005 6C9.00005 6 15 10.4189 15 12C15 13.5812 9 18 9 18',
  ]);
  static const arrowDown = RemyIconData([
    'M18 9.00005C18 9.00005 13.5811 15 12 15C10.4188 15 6 9 6 9',
  ]);
  static const cancel = RemyIconData([
    'M18.9991 19L5 5.00098',
    'M19 5L5.00092 18.999',
  ]);
  static const tick = RemyIconData(['M5 14L8.5 17.5L19 6.5']);
  static const add = RemyIconData([
    'M12.001 4.00101V20.001',
    'M20.001 12.001L4.00098 12.001',
  ]);
  static const mic = RemyIconData([
    'M7 6.5C7 4.01472 9.01472 2 11.5 2C13.9853 2 16 4.01472 16 6.5V11.5C16 13.9853 13.9853 16 11.5 16C9.01472 16 7 13.9853 7 11.5V6.5Z',
    'M11.5 19H11.0828C7.57267 19 4.57706 16.4623 4 13M11.5 19H11.9172C15.4273 19 18.4229 16.4623 19 13M11.5 19V22',
  ]);
  static const arrowUp = RemyIconData([
    'M12 5.5V19',
    'M18 11C18 11 13.5811 5.00001 12 5C10.4188 4.99999 6 11 6 11',
  ]);

  static const all = [
    arrowLeft,
    arrowRight,
    arrowDown,
    cancel,
    tick,
    add,
    mic,
    arrowUp,
  ];
}

final _token = RegExp(r'[A-Za-z]|-?(?:\d+\.?\d*|\.\d+)');

/// Reads the small part of SVG path syntax these icons use: absolute M, L, H,
/// V, C and Z. Anything else is an error, not a silent wrong shape.
Path parseIconPath(String data) {
  final path = Path();
  final tokens = _token.allMatches(data).map((m) => m[0]!).toList();
  var i = 0;
  var x = 0.0;
  var y = 0.0;
  var command = '';
  double next() {
    if (i >= tokens.length) throw FormatException('icon path ends early', data);
    return double.parse(tokens[i++]);
  }

  while (i < tokens.length) {
    if (RegExp(r'^[A-Za-z]$').hasMatch(tokens[i])) {
      command = tokens[i++];
      if (command == 'Z') path.close();
      continue;
    }
    switch (command) {
      case 'M':
        x = next();
        y = next();
        path.moveTo(x, y);
        command = 'L';
      case 'L':
        x = next();
        y = next();
        path.lineTo(x, y);
      case 'H':
        x = next();
        path.lineTo(x, y);
      case 'V':
        y = next();
        path.lineTo(x, y);
      case 'C':
        final x1 = next(), y1 = next(), x2 = next(), y2 = next();
        x = next();
        y = next();
        path.cubicTo(x1, y1, x2, y2, x, y);
      default:
        throw FormatException(
          'icon path command not supported: $command',
          data,
        );
    }
  }
  return path;
}

class RemyIcon extends StatelessWidget {
  const RemyIcon(
    this.icon, {
    super.key,
    required this.size,
    required this.color,
    this.stroke = 1.5,
  });

  final RemyIconData icon;
  final double size;
  final Color color;

  /// Line thickness in screen px.
  final double stroke;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _IconPainter(icon, color, stroke),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.color, this.stroke);

  final RemyIconData icon;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = stroke / scale
      ..color = color;
    canvas.scale(scale);
    for (final data in icon.paths) {
      canvas.drawPath(parseIconPath(data), paint);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color || old.stroke != stroke;
}
