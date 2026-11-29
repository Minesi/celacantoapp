// lib/app_theme.dart
// Tema visual único do app (cores da marca Celacanto) e utilitários de layout responsivo
// para celular, tablet e computador.
import 'package:flutter/material.dart';

class AppCores {
  static const azul = Color(0xFF0B5394);
  static const azulEscuro = Color(0xFF0A2E5C);
  static const verde = Color(0xFF2E9E5B);
  static const fundo = Color(0xFFF3F6FA);
}

class AppTheme {
  static ThemeData get claro {
    final esquema = ColorScheme.fromSeed(
      seedColor: AppCores.azul,
      primary: AppCores.azul,
      secondary: AppCores.verde,
      surface: Colors.white,
    );
    final raio = BorderRadius.circular(12);
    const paddingBotao = EdgeInsets.symmetric(vertical: 14, horizontal: 20);

    return ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      scaffoldBackgroundColor: AppCores.fundo,
      visualDensity: VisualDensity.standard,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppCores.azul,
        foregroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 2,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 19, fontWeight: FontWeight.w600, color: Colors.white),
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.blueGrey.shade100),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(borderRadius: raio, borderSide: BorderSide(color: Colors.blueGrey.shade200)),
        enabledBorder: OutlineInputBorder(borderRadius: raio, borderSide: BorderSide(color: Colors.blueGrey.shade200)),
        focusedBorder: OutlineInputBorder(borderRadius: raio, borderSide: const BorderSide(color: AppCores.azul, width: 2)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppCores.azul,
          foregroundColor: Colors.white,
          iconColor: Colors.white,
          padding: paddingBotao,
          shape: RoundedRectangleBorder(borderRadius: raio),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(padding: paddingBotao, shape: RoundedRectangleBorder(borderRadius: raio)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(padding: paddingBotao, shape: RoundedRectangleBorder(borderRadius: raio)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: raio)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: raio),
      ),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: raio)),
      dividerTheme: DividerThemeData(color: Colors.blueGrey.shade100),
      chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    );
  }
}

/// Pontos de quebra usados pelo layout responsivo.
class Tela {
  static const larguraTablet = 600.0;
  static const larguraDesktop = 1024.0;

  static double largura(BuildContext context) => MediaQuery.sizeOf(context).width;
  static bool ehCompacta(BuildContext context) => largura(context) < larguraTablet;
  static bool ehLarga(BuildContext context) => largura(context) >= larguraDesktop;

  /// Margem lateral proporcional à tela.
  static double margem(BuildContext context) {
    final w = largura(context);
    if (w >= larguraDesktop) return 32;
    if (w >= larguraTablet) return 24;
    return 16;
  }

  /// Padding de páginas roláveis: em telas largas, cresce nas laterais para centralizar o
  /// conteúdo em [larguraMaxima], mantendo a rolagem em toda a janela.
  static EdgeInsets paddingConteudo(BuildContext context, {double larguraMaxima = 1100, double vertical = 24}) {
    final w = largura(context);
    final base = margem(context);
    final lateral = w - 2 * base > larguraMaxima ? (w - larguraMaxima) / 2 : base;
    return EdgeInsets.symmetric(horizontal: lateral, vertical: vertical);
  }
}

/// Centraliza o conteúdo e limita a largura para que telas largas (tablet deitado, monitor)
/// não espalhem formulários e listas de ponta a ponta.
class ConteudoResponsivo extends StatelessWidget {
  final Widget child;
  final double larguraMaxima;

  const ConteudoResponsivo({super.key, required this.child, this.larguraMaxima = 1100});

  /// Formulários e telas de leitura (perfil, cadastro, configurações).
  const ConteudoResponsivo.estreito({super.key, required this.child}) : larguraMaxima = 760;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: larguraMaxima),
        child: child,
      ),
    );
  }
}
