import 'package:flutter_test/flutter_test.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/models/productomodel.dart';
import 'package:tacos/providers/comanda_borrador_provider.dart';

void main() {
  final taco = Producto(id: 'a', nombre: 'Taco de pastor', precio: 18, categoria: 'Tacos');
  final refresco = Producto(id: 'b', nombre: 'Refresco', precio: 20, categoria: 'Bebidas');

  test('el borrador agrupa el mismo producto y calcula el total', () {
    final b = ComandaBorradorProvider();
    b.agregar(taco);
    b.agregar(taco);
    b.agregar(refresco);

    expect(b.lineas.length, 2);
    expect(b.cantidadDe(taco), 2);
    expect(b.total, 56);
  });

  test('quitar uno baja la cantidad y elimina la linea al llegar a cero', () {
    final b = ComandaBorradorProvider();
    b.agregar(taco);
    b.agregar(taco);

    b.quitarUno(0);
    expect(b.cantidadDe(taco), 1);
    b.quitarUno(0);
    expect(b.vacia, isTrue);
  });

  test('un producto con notas queda en una linea separada', () {
    final b = ComandaBorradorProvider();
    b.agregar(taco);
    b.ponerNotas(0, 'sin cebolla');
    b.agregar(taco);

    expect(b.lineas.length, 2);
    expect(b.lineas.first.notas, 'sin cebolla');
  });

  test('el total de una comanda se calcula desde sus lineas', () {
    final c = Comanda(
      id: '1',
      cuentaId: 'c',
      etiqueta: '3',
      paraLlevar: false,
      estado: EstadoComanda.pendiente,
      creada: null,
      lineas: [
        LineaComanda(productoId: 'a', nombre: 'Taco', precio: 18, cantidad: 3),
        LineaComanda(productoId: 'b', nombre: 'Refresco', precio: 20, cantidad: 1),
      ],
    );
    expect(c.total, 74);
  });
}
