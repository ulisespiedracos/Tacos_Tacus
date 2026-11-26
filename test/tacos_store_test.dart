import 'package:flutter_test/flutter_test.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/models/cuentamodel.dart';
import 'package:tacos/state/tacos_store.dart';

LineaComanda _linea(double precio, int cantidad) => LineaComanda(productoId: 'p', nombre: 'Taco de pastor', precio: precio, cantidad: cantidad);

void main() {
  late TacosStore store;

  setUp(() => store = TacosStore());

  test('una mesa solo tiene una cuenta abierta', () {
    final a = store.abrirCuentaMesa('06');
    final b = store.abrirCuentaMesa('06');
    expect(b.id, a.id);
  });

  test('solo se edita y se cancela una comanda pendiente', () {
    final cuenta = store.abrirCuentaMesa('06');
    final comanda = store.enviarComanda(cuenta.id, [_linea(18, 2)]);

    store.avanzar(comanda); // preparando
    final enCurso = store.cuentaPorId(cuenta.id)!.comandas.single;
    expect(store.editarComanda(enCurso, [_linea(18, 5)]), isFalse);
    expect(store.cancelarComanda(enCurso), isFalse);
  });

  test('no se cobra con comandas en curso (arco inhibidor de tc)', () {
    final cuenta = store.abrirCuentaMesa('06');
    final comanda = store.enviarComanda(cuenta.id, [_linea(18, 2)]);
    expect(store.puedeCobrar(store.cuentaPorId(cuenta.id)!), isFalse);

    store.avanzar(comanda); // preparando
    store.avanzar(store.cuentaPorId(cuenta.id)!.comandas.single); // lista
    store.avanzar(store.cuentaPorId(cuenta.id)!.comandas.single); // entregada
    expect(store.puedeCobrar(store.cuentaPorId(cuenta.id)!), isTrue);
  });

  test('el cobro en efectivo calcula el cambio y libera la mesa', () {
    final cuenta = store.abrirCuentaMesa('06');
    var comanda = store.enviarComanda(cuenta.id, [_linea(18, 2), _linea(22, 1)]);
    for (var i = 0; i < 3; i++) {
      store.avanzar(comanda);
      comanda = store.cuentaPorId(cuenta.id)!.comandas.single;
    }

    expect(store.cobrar(cuenta.id, MetodoPago.efectivo, 50), isNull); // total 58, no alcanza
    final pagada = store.cobrar(cuenta.id, MetodoPago.efectivo, 100)!;
    expect(pagada.total, 58);
    expect(pagada.cambio, 42);
    expect(store.cuentaDeMesa('06'), isNull);
  });

  test('no se cancela una cuenta con comandas en preparación, y se cancela con motivo si no', () {
    final cuenta = store.abrirCuentaMesa('06');
    final comanda = store.enviarComanda(cuenta.id, [_linea(18, 2)]);
    store.avanzar(comanda); // preparando
    expect(store.cancelarCuenta(cuenta.id, 'Cliente se retiró'), isNull);

    final otra = store.abrirCuentaMesa('03');
    store.enviarComanda(otra.id, [_linea(18, 1)]);
    final cancelada = store.cancelarCuenta(otra.id, 'Pedido duplicado')!;
    expect(cancelada.estado, EstadoCuenta.cancelada);
    expect(cancelada.comandas.single.estado, EstadoComanda.cancelada);
    expect(store.cuentaDeMesa('03'), isNull);
  });

  test('las comandas canceladas no suman al total de la cuenta', () {
    final cuenta = store.abrirCuentaMesa('06');
    final a = store.enviarComanda(cuenta.id, [_linea(18, 2)]);
    store.enviarComanda(cuenta.id, [_linea(22, 1)]);
    store.cancelarComanda(a);
    expect(store.cuentaPorId(cuenta.id)!.total, 22);
  });

  test('cerrar el día deja los contadores en cero', () {
    expect(store.reporte.cuentas, greaterThan(0));
    store.cerrarDia();
    expect(store.reporte.cuentas, 0);
    expect(store.reporte.ventas, 0);
  });
}
