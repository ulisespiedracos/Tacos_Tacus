import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos_servidor/almacen_sqlite.dart';

/// Pruebas de la base de datos del servidor (S1), de las vistas por sitio, del
/// corte automático y del respaldo.
void main() {
  Map<String, dynamic> pedido(Negocio n, String mesa, {int cantidad = 2}) => {
        'etiqueta': mesa,
        'paraLlevar': false,
        'lineas': [LineaComanda(productoId: n.productos.first.id, nombre: '', precio: 0, cantidad: cantidad).toMap()],
      };

  Map<String, dynamic> ref(Comanda c) => {'cuentaId': c.cuentaId, 'comandaId': c.id, 'desde': c.estado.name};

  /// Ejecuta una acción y guarda lo que cambió, como hace el servidor.
  Resultado hacer(Negocio n, AlmacenSqlite a, String accion, Map<String, dynamic> datos) {
    final r = n.ejecutar(accion, datos);
    if (r.ok) a.guardar(n.tomarCambios(), n);
    return r;
  }

  group('base de datos SQLite', () {
    test('lo que se guarda se recupera tal cual al reiniciar', () {
      final a = AlmacenSqlite.enMemoria();
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      n.tomarCambios();

      hacer(n, a, 'enviarComanda', pedido(n, '03'));
      final c = n.cuentaDeMesa('03')!.comandas.single;
      hacer(n, a, 'avanzar', ref(c));

      final recuperado = a.cargar()!;
      expect(recuperado.cuentaDeMesa('03')!.comandas.single.estado, EstadoComanda.preparando);
      expect(recuperado.cuentaDeMesa('03')!.total, n.cuentaDeMesa('03')!.total);
      expect(recuperado.cola.length, 1);
      expect(recuperado.productos.length, n.productos.length);
      a.cerrar();
    });

    test('el índice único impide dos cuentas abiertas en la misma mesa', () {
      final a = AlmacenSqlite.enMemoria();
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      hacer(n, a, 'enviarComanda', pedido(n, '01'));

      expect(
        () => a.consultar("INSERT INTO cuenta (id_cuenta, numero_mesa, para_llevar, estado, abierta_en) VALUES ('z','01',0,'abierta','2026-01-01')"),
        throwsA(isA<SqliteException>()),
      );
      a.cerrar();
    });

    test('el cobro guarda cuenta pagada y pago, y los números siguen donde iban', () {
      final a = AlmacenSqlite.enMemoria();
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      hacer(n, a, 'enviarComanda', pedido(n, '02'));
      for (var i = 0; i < 3; i++) {
        hacer(n, a, 'avanzar', ref(n.cuentaDeMesa('02')!.comandas.single));
      }
      final id = n.cuentaDeMesa('02')!.id;
      expect(hacer(n, a, 'cobrar', {'cuentaId': id, 'metodo': 'efectivo', 'recibido': 100, 'total': 36.0}).ok, isTrue);

      final pago = a.consultar('SELECT metodo, monto_recibido, ticket FROM pago').single;
      expect(pago['metodo'], 'efectivo');
      expect(pago['monto_recibido'], 100);
      expect(a.consultar("SELECT estado FROM cuenta WHERE id_cuenta = '$id'").single['estado'], 'pagada');

      final recuperado = a.cargar()!;
      hacer(recuperado, a, 'enviarComanda', pedido(recuperado, '02'));
      expect(recuperado.cuentaDeMesa('02')!.comandas.single.numero, 2); // la siguiente comanda, no la 1
      expect(recuperado.reporte.cuentas, 1);
      a.cerrar();
    });

    test('un error al guardar deshace todo (transacción)', () {
      final a = AlmacenSqlite.enMemoria();
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      n.ejecutar('enviarComanda', pedido(n, '01'));
      final cambios = n.tomarCambios();
      a.consultar('DROP TABLE linea_comanda'); // falla a mitad del guardado
      expect(() => a.guardar(cambios, n), throwsA(isA<SqliteException>()));
      expect(a.consultar('SELECT * FROM cuenta'), isEmpty); // la cuenta no quedó a medias
      a.cerrar();
    });

    test('el PIN se guarda cifrado, nunca en claro', () {
      final a = AlmacenSqlite.enMemoria();
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      final guardado = a.consultar('SELECT pin_hash FROM configuracion').single['pin_hash'] as String;
      expect(guardado, isNot('1234'));
      expect(guardado.length, 64);
      expect(guardado, Negocio.hashPin('1234'));
      a.cerrar();
    });
  });

  group('vistas por sitio (fragmentos)', () {
    late Negocio n;
    setUp(() => n = Negocio(demo: true));

    test('cocina recibe solo las comandas en curso', () {
      final v = n.vista('cocinero');
      expect(v.keys.toSet(), {'perfil', 'cola'});
      final replica = Negocio.desdeMapa(v);
      expect(replica.cola.length, n.cola.length);
      expect(replica.cuentasAbiertas, isEmpty); // no tiene CUENTA
      expect(replica.productos, isEmpty);
    });

    test('el mesero no recibe historial, ni productos ocultos, ni PIN', () {
      final v = n.vista('mesero');
      expect(v.containsKey('cerradas'), isFalse);
      expect(v.containsKey('cierres'), isFalse);
      expect(v.containsKey('pinHash'), isFalse);
      final replica = Negocio.desdeMapa(v);
      expect(replica.productos.every((p) => p.activo), isTrue);
      expect(replica.productos.length, lessThan(n.productos.length));
      expect(replica.cuentasAbiertas.length, n.cuentasAbiertas.length);
    });

    test('administración añade ocultos e historial', () {
      final v = n.vista('mesero', admin: true);
      final replica = Negocio.desdeMapa(v);
      expect(replica.productos.length, n.productos.length);
      expect(replica.reporte.ventas, n.reporte.ventas);
      expect(v.containsKey('pinHash'), isFalse);
    });

    test('las vistas de cocina pesan mucho menos que el estado completo', () {
      final completo = n.aMapa().toString().length;
      expect(n.vista('cocinero').toString().length, lessThan(completo ~/ 3));
    });
  });

  group('corte automático', () {
    Negocio conVentas() {
      final n = Negocio.inicial()..horaCorte = '03:00';
      n.inicioJornada = DateTime(2026, 12, 1, 18, 0);
      n.ejecutar('enviarComanda', pedido(n, '01'));
      for (var i = 0; i < 3; i++) {
        n.ejecutar('avanzar', ref(n.cuentaDeMesa('01')!.comandas.single));
      }
      n.ejecutar('cobrar', {'cuentaId': n.cuentasAbiertas.single.id, 'metodo': 'tarjeta', 'recibido': 0, 'total': 36.0});
      return n;
    }

    test('no cierra antes de la hora de corte', () {
      final n = conVentas();
      expect(n.corteAutomatico(DateTime(2026, 12, 1, 23, 59)), isFalse);
      expect(n.cierres, isEmpty);
    });

    test('cierra al pasar la hora de corte y archiva el día', () {
      final n = conVentas();
      expect(n.corteAutomatico(DateTime(2026, 12, 2, 3, 1)), isTrue);
      expect(n.cierres.single.automatico, isTrue);
      expect(n.cierres.single.ventas, 36);
      expect(n.cierres.single.fecha, '2026-12-01'); // la jornada que empezó el día 1
      expect(n.reporte.ventas, 0);
      // No vuelve a cerrar la misma jornada.
      expect(n.corteAutomatico(DateTime(2026, 12, 2, 3, 30)), isFalse);
      expect(n.cierres.length, 1);
    });

    test('un día sin ventas no genera cierre', () {
      final n = Negocio.inicial()..inicioJornada = DateTime(2026, 12, 1, 18, 0);
      expect(n.corteAutomatico(DateTime(2026, 12, 2, 4, 0)), isFalse);
      expect(n.cierres, isEmpty);
    });

    test('el cierre queda guardado en la base y sobrevive al reinicio', () {
      final a = AlmacenSqlite.enMemoria();
      final n = conVentas();
      a.guardar(n.todoComoCambios(), n);
      n.tomarCambios();
      n.corteAutomatico(DateTime(2026, 12, 2, 3, 1));
      a.guardar(n.tomarCambios(), n);

      expect(a.consultar('SELECT ventas, automatico FROM cierre_dia').single['automatico'], 1);
      final recuperado = a.cargar()!;
      expect(recuperado.cierres.single.ventas, 36);
      expect(recuperado.reporte.ventas, 0); // las ventas del día cerrado no cuentan en el nuevo
      expect(a.consultar('SELECT * FROM cuenta'), isNotEmpty); // pero el historial sigue en la base
      a.cerrar();
    });

    test('el cierre manual también se archiva', () {
      final n = conVentas();
      expect(n.ejecutar('cerrarDia', {}).ok, isTrue);
      expect(n.cierres.single.automatico, isFalse);
      expect(n.diaCerrado, isTrue);
    });
  });

  group('respaldo (S5)', () {
    late Directory temporal;
    setUp(() => temporal = Directory.systemTemp.createTempSync('tacos_respaldo'));
    tearDown(() => temporal.deleteSync(recursive: true));

    test('se copia la base, se limita el número de copias y se puede restaurar', () {
      final ruta = '${temporal.path}${Platform.pathSeparator}tacos.db';
      final a = AlmacenSqlite.abrir(ruta);
      final n = Negocio.inicial();
      a.guardar(n.todoComoCambios(), n);
      n.tomarCambios();
      hacer(n, a, 'enviarComanda', pedido(n, '04'));

      final carpeta = '${temporal.path}${Platform.pathSeparator}respaldos';
      final copia = a.respaldar(carpeta, ahora: DateTime(2026, 12, 1, 22, 0, 0));
      expect(File(copia).existsSync(), isTrue);

      // Después del respaldo entra otro pedido, que la copia no tiene.
      hacer(n, a, 'enviarComanda', pedido(n, '05'));
      for (var i = 0; i < 4; i++) {
        a.respaldar(carpeta, conservar: 3, ahora: DateTime(2026, 12, 1, 22, 1 + i, 0));
      }
      expect(Directory(carpeta).listSync().length, 3);
      a.cerrar();

      // Se restaura la primera copia (si fue borrada, usa la más antigua que queda).
      final viva = (Directory(carpeta).listSync().map((f) => f.path).toList()..sort()).first;
      AlmacenSqlite.restaurar(viva, ruta);
      expect(File('$ruta.anterior').existsSync(), isTrue);
      final reabierta = AlmacenSqlite.abrir(ruta);
      expect(reabierta.cargar()!.cuentaDeMesa('04'), isNotNull);
      reabierta.cerrar(); // en Windows no se puede borrar un archivo abierto
    });
  });
}
