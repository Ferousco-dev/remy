import 'package:flutter/widgets.dart';

import 'brand_marks.dart';
import 'icons.dart';
import 'tokens.dart';

/// The badge at the start of a connector or model row: the service's mark on
/// a plain tile, or its first letter when there is no mark for it.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.id, required this.name});

  final String id;
  final String name;

  @override
  Widget build(BuildContext context) {
    final mark = brandMarks[id];
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: RemyColors.mark,
        borderRadius: BorderRadius.all(Radius.circular(8)),
      ),
      child: ExcludeSemantics(
        child: mark == null
            ? Text(
                name.substring(0, 1).toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: RemyText.mark,
              )
            : CustomPaint(
                size: const Size.square(16),
                painter: _MarkPainter(mark),
              ),
      ),
    );
  }
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.mark);

  final BrandMarkData mark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(parseIconPath(mark.path), Paint()..color = mark.color);
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.mark != mark;
}
