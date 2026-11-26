import 'package:flutter/foundation.dart';

import '../models/comandamodel.dart';
import '../models/productomodel.dart';

/// Comanda que el mesero esta armando antes de enviarla a cocina.
class ComandaBorradorProvider extends ChangeNotifier {
  ComandaBorradorProvider([List<LineaComanda> inicial = const []]) {
    _lineas.addAll(inicial);
  }

  final List<LineaComanda> _lineas = [];

  List<LineaComanda> get lineas => List.unmodifiable(_lineas);
  bool get vacia => _lineas.isEmpty;
  double get total => _lineas.fold(0, (s, l) => s + l.subtotal);
  int get productos => _lineas.fold(0, (s, l) => s + l.cantidad);

  int cantidadDe(Producto p) =>
      _lineas.where((l) => l.productoId == p.id).fold(0, (s, l) => s + l.cantidad);

  void agregar(Producto p) {
    final i = _lineas.indexWhere((l) => l.productoId == p.id && l.notas.isEmpty);
    if (i >= 0) {
      _lineas[i] = _lineas[i].copyWith(cantidad: _lineas[i].cantidad + 1);
    } else {
      _lineas.add(LineaComanda(productoId: p.id, nombre: p.nombre, precio: p.precio, cantidad: 1));
    }
    notifyListeners();
  }

  void quitarUno(int indice) {
    final l = _lineas[indice];
    if (l.cantidad > 1) {
      _lineas[indice] = l.copyWith(cantidad: l.cantidad - 1);
    } else {
      _lineas.removeAt(indice);
    }
    notifyListeners();
  }

  void ponerNotas(int indice, String notas) {
    _lineas[indice] = _lineas[indice].copyWith(notas: notas.trim());
    notifyListeners();
  }

  void limpiar() {
    _lineas.clear();
    notifyListeners();
  }
}
