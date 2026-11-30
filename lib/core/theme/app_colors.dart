import 'package:flutter/material.dart';

/// Clefgolive palette — Royal Black surfaces, Emerald Green highlights and
/// Metallic Gold accents (sampled from the client UI reference screens).
class AppColors {
  AppColors._();

  // ── Royal Black surfaces ────────────────────────────────────────────────
  static const Color black = Color(0xFF000000);
  static const Color royalBlack = Color(0xFF020602);
  static const Color surface = Color(0xFF07170C);
  static const Color surfaceHigh = Color(0xFF0D2616);
  static const Color surfaceLow = Color(0xFF030B05);

  // ── Emerald Green ───────────────────────────────────────────────────────
  static const Color emerald = Color(0xFF12B012);
  static const Color emeraldBright = Color(0xFF2BE02B);
  static const Color emeraldDeep = Color(0xFF0A6B0A);
  static const Color emeraldGlow = Color(0xFF00C800);

  // ── Metallic Gold ───────────────────────────────────────────────────────
  static const Color gold = Color(0xFFF8D818);
  static const Color goldLight = Color(0xFFFFEE7A);
  static const Color goldMid = Color(0xFFF0B90B);
  static const Color goldDeep = Color(0xFFA86F00);

  // ── Accents ─────────────────────────────────────────────────────────────
  static const Color live = Color(0xFFE5222B);
  static const Color purple = Color(0xFF8B3DF2);
  static const Color pink = Color(0xFFFF3D8B);
  static const Color blue = Color(0xFF2E7BFF);
  static const Color cyan = Color(0xFF29D3FF);
  static const Color orange = Color(0xFFFF8A1F);

  // ── Text ────────────────────────────────────────────────────────────────
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Color(0xFFBCCBC0);
  static const Color textMuted = Color(0xFF7E9285);

  // ── Gradients ───────────────────────────────────────────────────────────
  static const LinearGradient goldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [goldLight, gold, goldMid, goldDeep],
    stops: [0, 0.35, 0.7, 1],
  );

  static const LinearGradient goldButtonGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFFFEE6B), Color(0xFFF8C617), Color(0xFFE09A00)],
  );

  static const LinearGradient emeraldGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3BE83B), Color(0xFF0F9A0F), Color(0xFF087008)],
  );

  static const LinearGradient cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0B2416), Color(0xFF051109)],
  );

  static const LinearGradient purpleGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A1670), Color(0xFF1B0A3A)],
  );

  static const LinearGradient liveGradient = LinearGradient(
    colors: [Color(0xFFFF4B4B), Color(0xFFC4141B)],
  );

  static const LinearGradient pkGradient = LinearGradient(
    colors: [Color(0xFFFF2D87), Color(0xFFB02DFF), Color(0xFF2E7BFF)],
  );
}
