import 'package:flutter/material.dart';

/// OrbitChat Logo Widget
/// A custom-drawn logo representing orbit rings with a chat bubble center
class OrbitChatLogo extends StatelessWidget {
  final double size;
  final bool showAnimation;
  final Color? color;

  const OrbitChatLogo({
    super.key,
    this.size = 120,
    this.showAnimation = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _OrbitChatLogoPainter(
        color: color,
        showAnimation: showAnimation,
      ),
    );
  }
}

class _OrbitChatLogoPainter extends CustomPainter {
  final Color? color;
  final bool showAnimation;

  _OrbitChatLogoPainter({
    this.color,
    this.showAnimation = true,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Define colors
    final primaryColor = color ?? const Color(0xFF6B46C1);
    final secondaryColor = color?.withOpacity(0.7) ?? const Color(0xFF8B5CF6);
    final tertiaryColor = color?.withOpacity(0.5) ?? const Color(0xFF7C3AED);

    // Outer orbit ring
    final outerRingPaint = Paint()
      ..color = tertiaryColor.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;

    canvas.drawCircle(center, radius * 0.85, outerRingPaint);

    // Middle orbit ring
    final middleRingPaint = Paint()
      ..color = secondaryColor.withOpacity(0.4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawCircle(center, radius * 0.65, middleRingPaint);

    // Inner orbit ring
    final innerRingPaint = Paint()
      ..color = primaryColor.withOpacity(0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    canvas.drawCircle(center, radius * 0.45, innerRingPaint);

    // Central chat bubble with gradient effect
    final chatBubbleGradient = RadialGradient(
      colors: [
        primaryColor,
        secondaryColor,
        tertiaryColor,
      ],
    );

    final chatBubblePaint = Paint()
      ..shader = chatBubbleGradient.createShader(
        Rect.fromCircle(center: center, radius: radius * 0.35),
      )
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, radius * 0.35, chatBubblePaint);

    // Chat bubble shine
    final shinePaint = Paint()
      ..color = Colors.white.withOpacity(0.2)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      Offset(center.dx - radius * 0.1, center.dy - radius * 0.1),
      radius * 0.15,
      shinePaint,
    );

    // Chat icon (speech bubble)
    final chatIconPaint = Paint()
      ..color = Colors.white.withOpacity(0.95)
      ..style = PaintingStyle.fill;

    final chatPath = Path();
    final chatCenter = center;
    final chatSize = radius * 0.25;

    // Draw chat bubble shape
    chatPath.addRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: chatCenter,
          width: chatSize * 1.6,
          height: chatSize * 1.2,
        ),
        const Radius.circular(8),
      ),
    );

    // Small triangle pointing down (chat tail)
    chatPath.moveTo(chatCenter.dx - chatSize * 0.3, chatCenter.dy + chatSize * 0.6);
    chatPath.lineTo(chatCenter.dx, chatCenter.dy + chatSize * 0.8);
    chatPath.lineTo(chatCenter.dx + chatSize * 0.3, chatCenter.dy + chatSize * 0.6);
    chatPath.close();

    canvas.drawPath(chatPath, chatIconPaint);

    // Three dots inside chat bubble (message indicator)
    final dotPaint = Paint()
      ..color = primaryColor.withOpacity(0.8)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      Offset(chatCenter.dx - chatSize * 0.4, chatCenter.dy),
      radius * 0.04,
      dotPaint,
    );
    canvas.drawCircle(
      chatCenter,
      radius * 0.04,
      dotPaint,
    );
    canvas.drawCircle(
      Offset(chatCenter.dx + chatSize * 0.4, chatCenter.dy),
      radius * 0.04,
      dotPaint,
    );

    // Orbiting dots
    final orbitDotPaint = Paint()
      ..color = secondaryColor
      ..style = PaintingStyle.fill;

    // Top orbit dot
    canvas.drawCircle(
      Offset(center.dx, center.dy - radius * 0.85),
      radius * 0.05,
      orbitDotPaint,
    );

    // Right orbit dot
    final rightDotPaint = Paint()
      ..color = secondaryColor.withOpacity(0.8)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(center.dx + radius * 0.85, center.dy),
      radius * 0.06,
      rightDotPaint,
    );

    // Bottom orbit dot
    final bottomDotPaint = Paint()
      ..color = secondaryColor.withOpacity(0.7)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(center.dx, center.dy + radius * 0.85),
      radius * 0.055,
      bottomDotPaint,
    );

    // Left orbit dot
    final leftDotPaint = Paint()
      ..color = secondaryColor.withOpacity(0.6)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(center.dx - radius * 0.85, center.dy),
      radius * 0.05,
      leftDotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Animated version of OrbitChat logo with rotation
class AnimatedOrbitChatLogo extends StatefulWidget {
  final double size;
  final Color? color;
  final Duration animationDuration;

  const AnimatedOrbitChatLogo({
    super.key,
    this.size = 120,
    this.color,
    this.animationDuration = const Duration(seconds: 8),
  });

  @override
  State<AnimatedOrbitChatLogo> createState() => _AnimatedOrbitChatLogoState();
}

class _AnimatedOrbitChatLogoState extends State<AnimatedOrbitChatLogo>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.animationDuration,
    )..repeat();
    _animation = Tween<double>(begin: 0, end: 2 * 3.14159).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Transform.rotate(
          angle: _animation.value,
          child: OrbitChatLogo(
            size: widget.size,
            color: widget.color,
            showAnimation: false,
          ),
        );
      },
    );
  }
}

