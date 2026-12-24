import 'package:flutter/widgets.dart';

/// A única cor que não é de tema nenhum.
///
/// Todas as outras são do tema e moram em `themes/evergreen_tokens.dart` — quem
/// precisa de uma pede ao `context.eg.colors`. Transparente não é uma escolha
/// de paleta: é a ausência de superfície, e valeria igual em qualquer tema.
abstract final class AppColors {
  static const transparent = Color(0x00000000);
}
