import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/auth/app_services.dart';
import '../../core/auth/session.dart';
import '../dashboard/dashboard_screen.dart';
import 'login_screen.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Session _session = AppServices.I.session;

  bool _minimumSplashElapsed = false;

  @override
  void initState() {
    super.initState();

    _session.addListener(_onChanged);

    if (_session.status == SessionStatus.restoring) {
      _session.restore();
    }

    // Beri waktu animasi pembuka, tanpa mengganggu pemulihan sesi.
    Future<void>.delayed(const Duration(milliseconds: 2800), () {
      if (mounted) {
        setState(() => _minimumSplashElapsed = true);
      }
    });
  }

  void _onChanged() {
    if (_session.status != SessionStatus.signedOut) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    });
  }

  @override
  void dispose() {
    _session.removeListener(_onChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _session,
      builder: (context, _) {
        // Splash tetap tampil selama animasi minimum atau sesi dipulihkan.
        if (!_minimumSplashElapsed ||
            _session.status == SessionStatus.restoring) {
          return const _SplashScreen();
        }

        return switch (_session.status) {
          SessionStatus.signedOut => const LoginScreen(),
          SessionStatus.signedIn => const DashboardScreen(),
          SessionStatus.restoring => const _SplashScreen(),
        };
      },
    );
  }
}

// ============================================================
// ANIMATED SPLASH SCREEN
// ============================================================

class _SplashScreen extends StatefulWidget {
  const _SplashScreen();

  @override
  State<_SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<_SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF07182D),
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: _TrackingBackgroundPainter(
                  progress: _controller.value,
                ),
              ),

              SafeArea(
                child: Column(
                  children: [
                    const Spacer(flex: 3),

                    // LOGO DAN BRANDING
                    TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 1000),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) {
                        return Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, 22 * (1 - value)),
                            child: Transform.scale(
                              scale: 0.88 + (0.12 * value),
                              child: child,
                            ),
                          ),
                        );
                      },

                      child: Column(
                        children: [
                          Container(
                            width: 300,
                            height: 115,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F9FF),
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF42BFFF)
                                      .withValues(alpha: 0.15),
                                  blurRadius: 35,
                                  spreadRadius: 2,
                                ),
                              ],
                            ),
                            child: Image.asset(
                              'assets/images/LOGITRACK-logo.png',
                              fit: BoxFit.contain,
                            ),
                          ),

                          const SizedBox(height: 20),

                          const Text(
                            'Pantau setiap pengiriman',
                            style: TextStyle(
                              fontSize: 13,
                              letterSpacing: 0.3,
                              color: Color(0xFFB9CBE0),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const Spacer(flex: 2),

                    // LOADING ANIMATION
                    Column(
                      children: [
                        Container(
                          width: 150,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFF294765),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: Align(
                              alignment: Alignment(
                                -1 + (2 * _controller.value),
                                0,
                              ),
                              child: Container(
                                width: 42,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF53D3FF),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(0xFF53D3FF)
                                          .withValues(alpha: 0.8),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 13),

                        const Text(
                          'Menyiapkan LogiTrack...',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 0.2,
                            color: Color(0xFFB9CBE0),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 48),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================
// TRACKING BACKGROUND
// ============================================================

class _TrackingBackgroundPainter extends CustomPainter {
  const _TrackingBackgroundPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    final background = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF07182D), Color(0xFF0C203A), Color(0xFF102D4D)],
      ).createShader(rect);

    canvas.drawRect(rect, background);

    // Pola titik digital.
    final dots = Paint()
      ..color = const Color(0xFF5B9CCB).withValues(alpha: 0.16);

    for (double y = 0.08; y < 0.95; y += 0.035) {
      for (double x = 0.04; x < 0.98; x += 0.055) {
        canvas.drawCircle(Offset(size.width * x, size.height * y), 0.8, dots);
      }
    }

    // Jalur sirkuit bagian atas.
    final topRoute = Path()
      ..moveTo(-10, size.height * 0.22)
      ..lineTo(size.width * 0.28, size.height * 0.22)
      ..quadraticBezierTo(
        size.width * 0.33,
        size.height * 0.22,
        size.width * 0.33,
        size.height * 0.17,
      )
      ..lineTo(size.width * 0.33, size.height * 0.12)
      ..lineTo(size.width * 0.72, size.height * 0.12)
      ..quadraticBezierTo(
        size.width * 0.77,
        size.height * 0.12,
        size.width * 0.77,
        size.height * 0.17,
      )
      ..lineTo(size.width + 10, size.height * 0.17);

    _drawTrace(canvas, topRoute, 0.23);

    // Jalur vertikal dekoratif.
    final sideRoute = Path()
      ..moveTo(size.width * 0.05, size.height * 0.38)
      ..lineTo(size.width * 0.05, size.height * 0.32)
      ..lineTo(size.width * 0.18, size.height * 0.32)
      ..lineTo(size.width * 0.18, size.height * 0.28);

    _drawTrace(canvas, sideRoute, 0.15);

    // Jalur tracking utama di bagian bawah.
    final activeRoute = Path()
      ..moveTo(-10, size.height * 0.80)
      ..lineTo(size.width * 0.28, size.height * 0.80)
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.80,
        size.width * 0.32,
        size.height * 0.76,
      )
      ..lineTo(size.width * 0.32, size.height * 0.73)
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.69,
        size.width * 0.37,
        size.height * 0.69,
      )
      ..lineTo(size.width * 0.46, size.height * 0.69)
      ..quadraticBezierTo(
        size.width * 0.51,
        size.height * 0.69,
        size.width * 0.51,
        size.height * 0.65,
      )
      ..lineTo(size.width * 0.51, size.height * 0.62)
      ..lineTo(size.width + 10, size.height * 0.62);

    _drawTrace(canvas, activeRoute, 0.28);

    // Animasi garis yang bergerak sepanjang rute.
    final metrics = activeRoute.computeMetrics().toList();

    if (metrics.isNotEmpty) {
      final metric = metrics.first;
      final animatedPath = metric.extractPath(0, metric.length * progress);

      final glowPaint = Paint()
        ..color = const Color(0xFF42C8FF).withValues(alpha: 0.22)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);

      final linePaint = Paint()
        ..color = const Color(0xFF50D4FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(animatedPath, glowPaint);
      canvas.drawPath(animatedPath, linePaint);
    }

    // Titik lokasi dengan efek pulse.
    _drawNode(
      canvas,
      Offset(size.width * 0.18, size.height * 0.80),
      const Color(0xFF50CFFF),
      progress,
    );

    _drawNode(
      canvas,
      Offset(size.width * 0.72, size.height * 0.62),
      const Color(0xFFFFBE55),
      (progress + 0.5) % 1,
    );

    _drawNode(
      canvas,
      Offset(size.width * 0.77, size.height * 0.17),
      const Color(0xFF50CFFF),
      (progress + 0.25) % 1,
    );
  }

  void _drawTrace(Canvas canvas, Path path, double opacity) {
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF4384B8).withValues(alpha: opacity)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  void _drawNode(Canvas canvas, Offset center, Color color, double phase) {
    final pulse = (math.sin(phase * math.pi * 2) + 1) / 2;

    canvas.drawCircle(
      center,
      9 + (pulse * 5),
      Paint()
        ..color = color.withValues(alpha: 0.10 + (pulse * 0.12))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    canvas.drawCircle(
      center,
      5,
      Paint()..color = color.withValues(alpha: 0.25),
    );

    canvas.drawCircle(center, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TrackingBackgroundPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

// ============================================================
// CUSTOM LOGO MARK
// ============================================================

class _TrackLogoPainter extends CustomPainter {
  const _TrackLogoPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final blue = Paint()
      ..color = const Color(0xFF07518C)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final cyan = Paint()
      ..color = const Color(0xFF159ED0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final mountain = Path()
      ..moveTo(3, size.height * 0.76)
      ..lineTo(size.width * 0.24, size.height * 0.39)
      ..lineTo(size.width * 0.39, size.height * 0.57)
      ..lineTo(size.width * 0.51, size.height * 0.42)
      ..lineTo(size.width * 0.72, size.height * 0.68);

    canvas.drawPath(mountain, blue);

    final second = Path()
      ..moveTo(size.width * 0.22, size.height * 0.76)
      ..lineTo(size.width * 0.43, size.height * 0.53)
      ..lineTo(size.width * 0.56, size.height * 0.65)
      ..lineTo(size.width * 0.76, size.height * 0.37);

    canvas.drawPath(second, cyan);

    final arrow = Path()
      ..moveTo(size.width * 0.59, size.height * 0.40)
      ..lineTo(size.width * 0.98, size.height * 0.08)
      ..lineTo(size.width * 0.89, size.height * 0.48)
      ..lineTo(size.width * 0.83, size.height * 0.34)
      ..lineTo(size.width * 0.59, size.height * 0.40);

    canvas.drawPath(
      arrow,
      Paint()
        ..color = const Color(0xFFF4A62A)
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _TrackLogoPainter oldDelegate) => false;
}
