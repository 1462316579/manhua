import 'dart:async';

import 'package:flutter/material.dart';

import 'api_config.dart';
import 'auth_service.dart';

class SplashPage extends StatefulWidget {
  final Widget nextPage;
  const SplashPage({super.key, required this.nextPage});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    // 启动时恢复登录态 token
    await AuthService.loadToken();
    await Future.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => widget.nextPage,
        transitionsBuilder: (_, animation, __, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final domain = Uri.tryParse(ApiConfig.baseUrl)?.host ?? ApiConfig.baseUrl;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F7F5),
      body: Stack(
        children: [
          // 左下角极淡背景抽象水印暗纹
          Positioned.fill(
            child: CustomPaint(
              painter: _SplashBgWatermarkPainter(),
            ),
          ),
          // 主体内容（整体居中）
          SafeArea(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 中间图标 + “栗子漫画”
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildLogoBlock(),
                      const SizedBox(height: 18),
                      const Text(
                        '栗子漫画',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF1A1A1A),
                          height: 1.1,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 34),
                  // 底部域名胶囊
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFEFEF),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      domain,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF555555),
                        letterSpacing: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 栗子漫画 Logo 块（精修版，参考用户图）
  Widget _buildLogoBlock() {
    return SizedBox(
      width: 136,
      height: 136,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 柔和投影底板
          Container(
            width: 126,
            height: 126,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFB49A5A).withOpacity(0.14),
                  blurRadius: 30,
                  spreadRadius: 2,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30),
              child: Image.asset(
                'assets/images/app_icon.png',
                width: 126,
                height: 126,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: CustomPaint(
                    size: const Size(72, 60),
                    painter: _ChestnutEggLogoPainter(),
                  ),
                ),
              ),
            ),
          ),
          // 右上角白色小托底 + 黄色装饰圆点
          Positioned(
            right: 2,
            top: 4,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Color(0xFFF3C64A),
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 左下角背景暗纹（低透明度抽象笔触）
class _SplashBgWatermarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8B8B8B).withOpacity(0.03)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    // 左下角几条抽象线条，模拟图片里的淡水印
    final baseX = -10.0;
    final baseY = size.height * 0.68;

    final p1 = Path()
      ..moveTo(baseX + 10, baseY + 120)
      ..quadraticBezierTo(baseX + 90, baseY + 40, baseX + 170, baseY + 95)
      ..quadraticBezierTo(baseX + 210, baseY + 130, baseX + 260, baseY + 120);
    canvas.drawPath(p1, paint);

    final p2 = Path()
      ..moveTo(baseX + 40, baseY + 160)
      ..quadraticBezierTo(baseX + 120, baseY + 80, baseX + 210, baseY + 145);
    canvas.drawPath(p2, paint);

    final p3 = Path()
      ..moveTo(baseX + 70, baseY + 190)
      ..quadraticBezierTo(baseX + 150, baseY + 120, baseX + 250, baseY + 175)
      ..quadraticBezierTo(baseX + 300, baseY + 205, baseX + 340, baseY + 185);
    canvas.drawPath(p3, paint..strokeWidth = 1.0);

    final p4 = Path()
      ..moveTo(baseX + 150, baseY + 210)
      ..quadraticBezierTo(baseX + 210, baseY + 165, baseX + 290, baseY + 205);
    canvas.drawPath(p4, paint);

    // 几个淡色小圆点/块，增加“栗子/抽象图形”氛围
    final dotPaint = Paint()
      ..color = const Color(0xFF8B8B8B).withOpacity(0.025)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(baseX + 165, baseY + 112), 10, dotPaint);
    canvas.drawCircle(Offset(baseX + 230, baseY + 160), 7, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// 中间“栗子壳 + 白色圆 + 黄色蛋黄”图形
class _ChestnutEggLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.50, size.height * 0.52);

    // 栗子壳（深灰/黑，带轻微圆角的不规则外轮廓）
    final shellPaint = Paint()
      ..color = const Color(0xFF4A4A4A)
      ..style = PaintingStyle.fill;

    final shellPath = Path();
    shellPath.moveTo(center.dx - 25, center.dy - 18);
    shellPath.quadraticBezierTo(center.dx - 30, center.dy - 2, center.dx - 22, center.dy + 16);
    shellPath.quadraticBezierTo(center.dx - 10, center.dy + 28, center.dx + 2, center.dy + 28);
    shellPath.quadraticBezierTo(center.dx + 14, center.dy + 24, center.dx + 18, center.dy + 14);
    shellPath.quadraticBezierTo(center.dx + 8, center.dy + 6, center.dx + 2, center.dy - 2);
    shellPath.quadraticBezierTo(center.dx - 4, center.dy - 12, center.dx - 12, center.dy - 22);
    shellPath.quadraticBezierTo(center.dx - 20, center.dy - 24, center.dx - 25, center.dy - 18);
    shellPath.close();
    canvas.drawPath(shellPath, shellPaint);

    // 壳顶部小尖（栗子蒂）
    final tipPath = Path()
      ..moveTo(center.dx - 16, center.dy - 23)
      ..quadraticBezierTo(center.dx - 11, center.dy - 30, center.dx - 6, center.dy - 23)
      ..quadraticBezierTo(center.dx - 11, center.dy - 20, center.dx - 16, center.dy - 23)
      ..close();
    canvas.drawPath(tipPath, shellPaint);

    // 白色“蛋白”主体（略向右下的圆）
    final eggWhitePaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final eggCenter = Offset(center.dx + 8, center.dy + 4);
    canvas.drawCircle(eggCenter, 17.5, eggWhitePaint);

    // 白色圆边缘细线（让白圆更清晰）
    final eggStroke = Paint()
      ..color = const Color(0xFFEDEDED)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawCircle(eggCenter, 17.5, eggStroke);

    // 黄色蛋黄
    final yolkPaint = Paint()
      ..color = const Color(0xFFF2C94C)
      ..style = PaintingStyle.fill;
    final yolkCenter = Offset(eggCenter.dx + 7.5, eggCenter.dy - 2.5);
    canvas.drawCircle(yolkCenter, 8.2, yolkPaint);

    // 蛋黄高光（很轻）
    final highlightPaint = Paint()
      ..color = Colors.white.withOpacity(0.20)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(Offset(yolkCenter.dx - 2.2, yolkCenter.dy - 2.5), 2.1, highlightPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
