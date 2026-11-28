import 'package:flutter_test/flutter_test.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/nucleo/negocio.dart';

/// Reglas del negocio (las mismas que aplica el servidor).
void main() {
  late Negocio n;

  setUp(() => n = Negocio.inicial());

  Map<String, dynamic> pedido(String mesa, {int cantidad = 2, double precioDelCliente = 1}) => {
        'etiqueta': mesa,
        'paraLlevar': false,
        'lineas': [
          LineaComanda(productoId: n.productos.first.id, nombre: 'x', precio: precioDelCliente, cantidad: cantidad).toMap(),
        ],
      };

  Map<String, dynamic> ref(Comanda c) => {'cuentaId': c.cuentaId, 'comandaId': c.id, 'desde': c.estado.name};
  Comanda unica(String mesa) => n.cuentaDeMesa(mesa)!.comandas.single;

  test('una mesa solo tiene una cuenta abierta', () {
    n.ejecutar('enviarComanda', pedido('01'));
    n.ejecutar('enviarComanda', pedido('01'));
    expect(n.cuentasAbiertas.length, 1);
    expect(n.cuentaDeMesa('01')!.comandas.length, 2);
  });

  test('el precio lo pone el menú del servidor, no el cliente', () {
    n.ejecutar('enviarComanda', pedido('01', precioDelCliente: 0.5));
    expect(unica('01').total, 36);
  });

  test('solo se edita y se cancela una comanda pendiente', () {
    n.ejecutar('enviarComanda', pedido('01'));
    n.ejecutar('avanzar', ref(unica('01'))); // preparando
    expect(n.ejecutar('cancelarComanda', ref(unica('01'))).ok, isFalse);
    expect(n.ejecutar('editarComanda', {...ref(unica('01')), 'lineas': pedido('01')['lineas']}).ok, isFalse);
  });

  test('dos dispositivos no avanzan dos veces la misma comanda', () {
    n.ejecutar('enviarComanda', pedido('01'));
    final vista = unica('01'); // ambos la ven pendiente
    expect(n.ejecutar('avanzar', ref(vista)).ok, isTrue);
    expect(n.ejecutar('avanzar', ref(vista)).ok, isFalse);
    expect(unica('01').estado, EstadoComanda.preparando);
  });

  test('no se cobra con comandas en curso, y al cobrar se libera la mesa', () {
    n.ejecutar('enviarComanda', pedido('01'));
    final id = n.cuentaDeMesa('01')!.id;
    Map<String, dynamic> pago(num recibido) => {'cuentaId': id, 'metodo': 'efectivo', 'recibido': recibido, 'total': 36.0};

    expect(n.ejecutar('cobrar', pago(100)).ok, isFalse);
    for (var i = 0; i < 3; i++) {
      n.ejecutar('avanzar', ref(unica('01')));
    }
    expect(n.ejecutar('cobrar', pago(10)).ok, isFalse);
    final r = n.ejecutar('cobrar', pago(100));
    expect(r.ok, isTrue);
    expect(r.datos['cuenta']['recibido'], 100);
    expect(n.cuentaDeMesa('01'), isNull);
  });

  test('cancelar cuenta exige motivo', () {
    n.ejecutar('enviarComanda', pedido('01'));
    final id = n.cuentaDeMesa('01')!.id;
    expect(n.ejecutar('cancelarCuenta', {'cuentaId': id, 'motivo': ''}).ok, isFalse);
    expect(n.ejecutar('cancelarCuenta', {'cuentaId': id, 'motivo': 'Pedido duplicado'}).ok, isTrue);
    expect(n.reporte.cancelaciones, 1);
  });

  test('datos con formato incorrecto se rechazan sin romper nada', () {
    expect(n.ejecutar('enviarComanda', {'lineas': 'no es una lista'}).ok, isFalse);
    expect(n.ejecutar('borrarTodo', {}).ok, isFalse);
  });

  test('el estado viaja y vuelve sin perder datos, y sin revelar el PIN', () {
    final demo = Negocio(demo: true);
    expect(demo.aMapa().containsKey('pin'), isFalse);
    final copia = Negocio.desdeMapa(demo.aMapa());
    expect(copia.cola.length, demo.cola.length);
    expect(copia.reporte.ventas, demo.reporte.ventas);
  });
}
