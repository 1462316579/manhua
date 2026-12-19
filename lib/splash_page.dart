import 'dart:async';
import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'api_config.dart';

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
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 24),
                // 核心 Logo 卡片
                _buildLogoCard(),
                const SizedBox(height: 46),
                // 主标题
                const Text(
                  '栗子漫画',
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF1F1F1F),
                    letterSpacing: 2.5,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 16),
                // 副标题
                const Text(
                  '简单好用的追漫神器',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF9A9A9A),
                    letterSpacing: 2.0,
                  ),
                ),
                const Spacer(flex: 36),
                // 底部域名胶囊
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFEFEF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    Uri.tryParse(ApiConfig.baseUrl)?.host ?? ApiConfig.baseUrl,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF555555),
                      letterSpacing: 1.0,
                    ),
                  ),
                ),
                const SizedBox(height: 68),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogoCard() {
    return SizedBox(
      width: 140,
      height: 140,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // 白色圆角正方形底板 + 柔和暖色扩散阴影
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
                  color: Color(0xFFF5C644),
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

// 绘制内部栗子/荷包蛋图形：粗黑不规则椭圆框 + 偏右黄色圆芯
class _ChestnutEggLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.5);
    final rect = Rect.fromCenter(
      center: center,
      width: size.width * 0.96,
      height: size.height * 0.86,
    );

    // 构建略微手绘感的不规则椭圆路径
    final ovalPath = Path()
      ..moveTo(rect.left + rect.width * 0.22, rect.top + rect.height * 0.06)
      ..cubicTo(
        rect.left + rect.width * 0.65, rect.top - rect.height * 0.02,
        rect.right + rect.width * 0.02, rect.top + rect.height * 0.18,
        rect.right - rect.width * 0.02, rect.top + rect.height * 0.52,
      )
      ..cubicTo(
        rect.right - rect.width * 0.05, rect.bottom - rect.height * 0.08,
        rect.left + rect.width * 0.58, rect.bottom + rect.height * 0.03,
        rect.left + rect.width * 0.24, rect.bottom - rect.height * 0.04,
      )
      ..cubicTo(
        rect.left - rect.width * 0.04, rect.bottom - rect.height * 0.14,
        rect.left - rect.width * 0.04, rect.top + rect.height * 0.18,
        rect.left + rect.width * 0.22, rect.top + rect.height * 0.06,
      )
      ..close();

    // 裁剪内部，填充偏右的黄色实心大圆
    canvas.save();
    canvas.clipPath(ovalPath);
    final yellowPaint = Paint()..color = const Color(0xFFF5C644);
    canvas.drawCircle(
      Offset(size.width * 0.61, size.height * 0.52),
      size.width * 0.34,
      yellowPaint,
    );
    canvas.restore();

    // 绘制黑色粗描边
    final borderPaint = Paint()
      ..color = const Color(0xFF1A1A1A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.5
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(ovalPath, borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// 左下角极淡水印暗纹（还原背景微弱层次感）
class _SplashBgWatermarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.55)
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(0, size.height * 0.42)
      ..quadraticBezierTo(size.width * 0.08, size.height * 0.55, size.width * 0.04, size.height * 0.68)
      ..quadraticBezierTo(size.width * 0.14, size.height * 0.78, size.width * 0.08, size.height * 0.90)
      ..quadraticBezierTo(size.width * 0.22, size.height * 0.96, size.width * 0.18, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
