import 'package:flutter/material.dart';

/// The thin notched frame drawn round the main menu and the pause menu.
class MenuFramePainter extends CustomPainter {
  const MenuFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      size.width * .09,
      size.height * .07,
      size.width * .91,
      size.height * .93,
    );
    final paint = Paint()
      ..color = const Color(0x82D2D4D0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawRect(rect, paint);

    final corner = 18.0;
    final notch = 7.0;
    final details = Path()
      ..moveTo(rect.left + corner, rect.top)
      ..lineTo(rect.left + notch, rect.top)
      ..lineTo(rect.left + notch, rect.top + notch)
      ..lineTo(rect.left, rect.top + notch)
      ..moveTo(rect.right - corner, rect.top)
      ..lineTo(rect.right - notch, rect.top)
      ..lineTo(rect.right - notch, rect.top + notch)
      ..lineTo(rect.right, rect.top + notch)
      ..moveTo(rect.left + corner, rect.bottom)
      ..lineTo(rect.left + notch, rect.bottom)
      ..lineTo(rect.left + notch, rect.bottom - notch)
      ..lineTo(rect.left, rect.bottom - notch)
      ..moveTo(rect.right - corner, rect.bottom)
      ..lineTo(rect.right - notch, rect.bottom)
      ..lineTo(rect.right - notch, rect.bottom - notch)
      ..lineTo(rect.right, rect.bottom - notch);
    canvas.drawPath(details, paint..color = const Color(0xC2D2D4D0));
  }

  @override
  bool shouldRepaint(covariant MenuFramePainter oldDelegate) => false;
}
