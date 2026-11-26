import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum Rol { mesero, cocinero }

/// Rol elegido en este dispositivo; se recuerda entre sesiones.
class RolProvider extends ChangeNotifier {
  static const _clave = 'rol';

  Rol? _rol;
  bool _cargado = false;

  Rol? get rol => _rol;
  bool get cargado => _cargado;

  Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    final guardado = prefs.getString(_clave);
    _rol = Rol.values.where((r) => r.name == guardado).firstOrNull;
    _cargado = true;
    notifyListeners();
  }

  Future<void> elegir(Rol? rol) async {
    _rol = rol;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (rol == null) {
      await prefs.remove(_clave);
    } else {
      await prefs.setString(_clave, rol.name);
    }
  }
}
