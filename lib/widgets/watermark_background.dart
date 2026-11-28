import 'package:flutter/material.dart';

/// A widget that wraps its [child] with a low-opacity Awash Bank logo watermark.
/// Use this as the body wrapper for every screen after login.
class WatermarkBackground extends StatelessWidget {
  final Widget child;
  final double opacity;

  const WatermarkBackground({
    super.key,
    required this.child,
    this.opacity = 0.07,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Watermark rendered first (bottom layer)
        IgnorePointer(
          child: Align(
            alignment: Alignment.center,
            child: Opacity(
              opacity: opacity,
              child: Image.asset(
                'assets/images/99826D0F-E749-4B1A-9FD6-D94884B2E4F9-1785140937670.jpg',
                width: double.infinity,
                fit: BoxFit.contain,
                semanticLabel: 'Awash Bank watermark background',
              ),
            ),
          ),
        ),
        // Child rendered on top so it is fully interactive and visible
        child,
      ],
    );
  }
}

/// A reusable Developer Credit widget with photo, shown at the bottom of screens.
class DeveloperCreditWidget extends StatelessWidget {
  const DeveloperCreditWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0A1628), Color(0xFF1A3A6B)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFFF8C00).withAlpha(100),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Developer photo
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: const Color(0xFFFF8C00).withAlpha(180),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFFF8C00).withAlpha(60),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7.5),
              child: Image.asset(
                'assets/images/F140F368-AFAF-4C39-9C76-96687AAEF8F6-1789243320441.jpg',
                fit: BoxFit.cover,
                semanticLabel: 'Developer Hussien H profile photo',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Developed by Hussien.H',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFFF8C00),
                  letterSpacing: 0.3,
                ),
              ),
              Text(
                'Awash Bank · Daily KPI System',
                style: TextStyle(
                  fontSize: 10,
                  color: const Color(0xFFFFAA33).withAlpha(160),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
