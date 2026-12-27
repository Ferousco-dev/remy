import 'package:flutter/widgets.dart';

/// The one place colours live. Screens never use a colour that is not here.
abstract final class RemyColors {
  static const screen = Color(0xFFFCFCFC);
  static const sheet = Color(0xFFF4F4F2);
  static const group = Color(0xFFFCFCFC);
  static const card = Color(0xFFFFFFFF);
  static const cardBorder = Color(0xFFEAEAE8);
  static const text = Color(0xFF0B0B0B);
  static const title = Color(0xFF111111);
  static const text2 = Color(0xFF666664);
  static const icon = Color(0xFF3A3A38);
  static const hairline = Color(0xFFE0E0DE);
  static const check = Color(0xFF284A8C);
  static const chip = Color(0xFFDBD9D6);
  static const chipText = Color(0xFF2E2E2B);
  static const grabber = Color(0xFFADADAB);
  static const headerButton = Color(0xFFFAFAFA);
  static const pressed = Color(0xFFF0F0EE);
  static const send = Color(0xFFF2A898);
  static const onSend = Color(0xFFFFFFFF);
  static const scrim = Color(0xFF000000);
  static const shadowHair = Color(0x08000000);
  static const shadowCard = Color(0x0D000000);
  static const shadowButton = Color(0x14000000);
  static const shadowSheet = Color(0x1A000000);
  static const scrimOpacity = 0.29;
  static const bubbleUser = Color(0xFF8B4A1E);
  static const onBubbleUser = Color(0xFFFFFFFF);
  static const bubbleRemy = Color(0xFFEFEFEC);
  static const onBrand = Color(0xFFFFFFFF);
  static const field = Color(0xFFF0F0EE);
  static const switchOff = Color(0xFFDBD9D6);
  static const switchKnob = Color(0xFFFFFFFF);
  static const mark = Color(0xFFECEBE8);

  // Overdrive banner.
  static const bannerStart = Color(0xFF1E1436);
  static const bannerMidA = Color(0xFF22193D);
  static const bannerMidB = Color(0xFF2A1E48);
  static const bannerEnd = Color(0xFF302253);
  static const bannerTail = Color(0xFF2E214C);
  static const bannerGlow = Color(0xFF9678FF);
  static const bannerText = Color(0xFFF3EEFF);

  /// Taken from Remy's jumper. Used for the cursor, selection and focus ring.
  static const brand = Color(0xFF8B4A1E);
}

abstract final class RemyText {
  static const family = 'Satoshi';

  static const greeting = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 22,
    height: 28 / 22,
    letterSpacing: -0.22,
    color: RemyColors.text,
  );
  static const title = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 16,
    height: 20 / 16,
    color: RemyColors.title,
  );
  static const body = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 15,
    height: 20 / 15,
    color: RemyColors.text,
  );
  static const small = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 13,
    height: 18 / 13,
    color: RemyColors.text,
  );
  static const blurb = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 11.5,
    height: 15 / 11.5,
    color: RemyColors.text2,
  );
  static const footnote = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w500,
    fontSize: 11,
    height: 14.6 / 11,
    color: RemyColors.text2,
  );
  static const section = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 12,
    height: 16 / 12,
    color: RemyColors.text2,
  );
  static const mark = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 13,
    height: 1,
    color: RemyColors.icon,
  );
  static const chip = TextStyle(
    fontFamily: family,
    fontWeight: FontWeight.w700,
    fontSize: 9.5,
    height: 1.1,
    color: RemyColors.chipText,
  );
}

abstract final class RemyMotion {
  static const sheetIn = Duration(milliseconds: 380);
  static const sheetOut = Duration(milliseconds: 260);
  static const pageSlide = Duration(milliseconds: 320);
  static const reduced = Duration(milliseconds: 120);
  static const labelRelease = Duration(milliseconds: 150);
  static const heroMove = Duration(milliseconds: 420);
  static const expand = Duration(milliseconds: 220);
  static const switchFlip = Duration(milliseconds: 160);
  static const bannerLabelIn = Duration(milliseconds: 200);
  static const bannerLabelOut = Duration(milliseconds: 150);

  static const Curve spring = _Spring();
  static const Cubic page = Cubic(0.32, 0.72, 0, 1);
  static const Cubic easeIn = Cubic(0.4, 0, 1, 1);
}

/// A damped spring with under 1% overshoot, settled by the end.
class _Spring extends Curve {
  const _Spring();

  static const _points = <double>[
    0, 0.0652, 0.2081, 0.3741, 0.5323, 0.6681, 0.7765, 0.8581, 0.9165, //
    0.9562, 0.9816, 0.9968, 1.0049, 1.0085, 1.0093, 1.0087, 1.0073, 1.0058,
    1.0043, 1.003, 1.002, 1.0013, 1.0008, 1.0004, 1.0002, 1, 1,
  ];

  @override
  double transformInternal(double t) {
    final at = t * (_points.length - 1);
    final i = at.floor().clamp(0, _points.length - 2);
    return _points[i] + (_points[i + 1] - _points[i]) * (at - i);
  }
}
