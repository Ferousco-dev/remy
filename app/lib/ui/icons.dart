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
  static const camera = RemyIconData([
    'M12.6974 3.5H11.303C10.5884 3.5 10.2311 3.5 9.91067 3.612C9.71499 3.68039 9.53113 3.77879 9.36568 3.90367C9.09474 4.10816 8.89655 4.40544 8.50018 5L8.50017 5.00001C8.29717 5.30453 7.99794 5.75337 7.87867 5.87871C7.58314 6.18927 7.19563 6.39666 6.77329 6.47029C6.60284 6.5 6.41985 6.5 6.05387 6.5C5.07379 6.5 4.58376 6.5 4.18307 6.61342C3.18074 6.89716 2.39734 7.68055 2.1136 8.68289C2.00018 9.08357 2.00018 9.57361 2.00018 10.5537V14.5C2.00018 17.3284 2.00018 18.7426 2.87886 19.6213C3.75754 20.5 5.17176 20.5 8.00018 20.5H16.0002C18.8286 20.5 20.2428 20.5 21.1215 19.6213C22.0002 18.7426 22.0002 17.3284 22.0002 14.5V10.5537C22.0002 9.57361 22.0002 9.08357 21.8868 8.68289C21.603 7.68055 20.8196 6.89716 19.8173 6.61342C19.4166 6.5 18.9266 6.5 17.9465 6.5C17.5805 6.5 17.3975 6.5 17.2271 6.47029C16.8047 6.39666 16.4172 6.18927 16.1217 5.87871C16.0024 5.75336 15.7032 5.30451 15.5002 5C15.1038 4.40544 14.9056 4.10816 14.6347 3.90367C14.4692 3.77879 14.2854 3.68039 14.0897 3.612C13.7693 3.5 13.412 3.5 12.6974 3.5Z',
    'M16.0002 13C16.0002 15.2091 14.2093 17 12.0002 17C9.79104 17 8.00018 15.2091 8.00018 13C8.00018 10.7909 9.79104 9 12.0002 9C14.2093 9 16.0002 10.7909 16.0002 13Z',
    'M19.1252 9.5H19.0002M19.2502 9.5C19.2502 9.63807 19.1383 9.75 19.0002 9.75C18.8621 9.75 18.7502 9.63807 18.7502 9.5C18.7502 9.36193 18.8621 9.25 19.0002 9.25C19.1383 9.25 19.2502 9.36193 19.2502 9.5Z',
  ]);
  static const image = RemyIconData([
    'M9 7.5C9 8.3284 8.3284 9 7.5 9C6.6716 9 6 8.3284 6 7.5C6 6.6716 6.6716 6 7.5 6C8.3284 6 9 6.6716 9 7.5Z',
    'M2.5 12C2.5 7.52166 2.5 5.28249 3.89124 3.89124C5.28249 2.5 7.52166 2.5 12 2.5C16.4783 2.5 18.7175 2.5 20.1088 3.89124C21.5 5.28249 21.5 7.52166 21.5 12C21.5 16.4783 21.5 18.7175 20.1088 20.1088C18.7175 21.5 16.4783 21.5 12 21.5C7.52166 21.5 5.28249 21.5 3.89124 20.1088C2.5 18.7175 2.5 16.4783 2.5 12Z',
    'M5 21C9.37246 15.775 14.2741 8.88406 21.4975 13.5424',
  ]);
  static const file = RemyIconData([
    'M8 17H16',
    'M8 13H12',
    'M13 2.5V3C13 5.82843 13 7.24264 13.8787 8.12132C14.7574 9 16.1716 9 19 9H19.5M20 10.6569V14C20 17.7712 20 19.6569 18.8284 20.8284C17.6569 22 15.7712 22 12 22C8.22876 22 6.34315 22 5.17157 20.8284C4 19.6569 4 17.7712 4 14V9.45584C4 6.21082 4 4.58831 4.88607 3.48933C5.06508 3.26731 5.26731 3.06508 5.48933 2.88607C6.58831 2 8.21082 2 11.4558 2C12.1614 2 12.5141 2 12.8372 2.11401C12.9044 2.13772 12.9702 2.165 13.0345 2.19575C13.3436 2.34355 13.593 2.593 14.0919 3.09188L18.8284 7.82843C19.4065 8.40649 19.6955 8.69552 19.8478 9.06306C20 9.4306 20 9.83935 20 10.6569Z',
  ]);
  static const menu = RemyIconData(['M4 5L16 5', 'M4 12L20 12', 'M4 19L12 19']);
  static const compose = RemyIconData([
    'M16.4249 4.60509L17.4149 3.6151C18.2351 2.79497 19.5648 2.79497 20.3849 3.6151C21.205 4.43524 21.205 5.76493 20.3849 6.58507L19.3949 7.57506M16.4249 4.60509L9.76558 11.2644C9.25807 11.772 8.89804 12.4078 8.72397 13.1041L8 16L10.8959 15.276C11.5922 15.102 12.228 14.7419 12.7356 14.2344L19.3949 7.57506M16.4249 4.60509L19.3949 7.57506',
    'M18.9999 13.5C18.9999 16.7875 18.9999 18.4312 18.092 19.5376C17.9258 19.7401 17.7401 19.9258 17.5375 20.092C16.4312 21 14.7874 21 11.4999 21H11C7.22876 21 5.34316 21 4.17159 19.8284C3.00003 18.6569 3 16.7712 3 13V12.5C3 9.21252 3 7.56879 3.90794 6.46244C4.07417 6.2599 4.2599 6.07417 4.46244 5.90794C5.56879 5 7.21252 5 10.5 5',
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
    camera,
    image,
    file,
    menu,
    compose,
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
