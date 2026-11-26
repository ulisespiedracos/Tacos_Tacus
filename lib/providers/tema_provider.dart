import 'package:flutter/material.dart';

/// Claro u oscuro. Arranca con el modo del sistema y el botón de la cabecera lo alterna.
class TemaProvider extends ChangeNotifier {
  ThemeMode _modo = ThemeMode.system;

  ThemeMode get modo => _modo;

  void alternar(BuildContext context) {
    final esOscuro = Theme.of(context).brightness == Brightness.dark;
    _modo = esOscuro ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
  }
}
