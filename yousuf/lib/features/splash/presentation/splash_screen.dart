import 'package:flutter/material.dart';

import 'package:yousuf/app/theme/app_colors.dart';

/// شاشة البداية — مطابقة لتصميم assets/شاشة البداية.png (SPEC §7.1).
///
/// الشعار + YOUSUF بخط Cinzel على شريط رملي + الشعار النصي + «صدقة جارية».
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.cream,
      body: SafeArea(
        child: Column(
          children: [
            Spacer(flex: 3),
            _LogoMark(),
            SizedBox(height: 28),
            _LatinBanner(),
            SizedBox(height: 20),
            Text(
              'رفيقك في الطاعة',
              style: TextStyle(
                fontFamily: 'Amiri',
                fontSize: 20,
                color: AppColors.deepTeal,
              ),
            ),
            SizedBox(height: 26),
            _Dots(),
            Spacer(flex: 4),
            Text(
              'صدقة جارية — فكرة يوسف',
              style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
            ),
            SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

/// الشعار داخل مربع فيروزي مدوّر — من أصول الهوية.
class _LogoMark extends StatelessWidget {
  const _LogoMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        color: AppColors.deepTeal,
        borderRadius: BorderRadius.circular(34),
        boxShadow: [
          BoxShadow(
            color: AppColors.deepTeal.withValues(alpha: 0.25),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: const EdgeInsets.all(22),
      child: Image.asset(
        'assets/brand/logo_white.png',
        fit: BoxFit.contain,
      ),
    );
  }
}

/// شريط «YOUSUF» الرملي بخط Cinzel.
class _LatinBanner extends StatelessWidget {
  const _LatinBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 10),
      color: AppColors.deepSand,
      child: const Text(
        'YOUSUF',
        style: TextStyle(
          fontFamily: 'Cinzel',
          fontSize: 22,
          letterSpacing: 6,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final color in const [
          AppColors.brandTeal,
          Color(0xFF6FA3AE),
          AppColors.deepTeal,
        ])
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
      ],
    );
  }
}
