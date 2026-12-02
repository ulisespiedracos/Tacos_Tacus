import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/canal_tcp.dart' as tcp;
import 'package:tacos/red/canal_ws.dart' as ws;
import 'package:tacos/red/cliente_tacos.dart';
import 'package:tacos_servidor/almacen_sqlite.dart';
import 'package:tacos_servidor/servidor_tacos.dart';

/// Un dispositivo simulado: guarda la réplica y los eventos que recibe.
class _Dispositivo {
  _Dispositivo(String rol, int puerto, {bool web = false}) {
    cliente = ClienteTacos(
      host: '127.0.0.1',
      puerto: puerto,
      rol: rol,
      plataforma: web ? 'web' : 'android',
      abrir: web ? ws.abrirCanal : tcp.abrirCanal,
      reintento: const Duration(milliseconds: 100),
      alRecibirEstado: (e) => replica = Negocio.desdeMapa(e),
      alRecibirEvento: eventos.add,
      alCambiarConexion: (_) {},
    )..conectar();
  }

  late final ClienteTacos cliente;
  Negocio? replica;
  final eventos = <Map<String, dynamic>>[];
}

Future<void> _hasta(bool Function() condicion) async {
  final limite = DateTime.now().add(const Duration(seconds: 8));
  while (!condicion()) {
    if (DateTime.now().isAfter(limite)) fail('La condición no se cumplió a tiempo');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  late ServidorTacos servidor;
  final dispositivos = <_Dispositivo>[];

  _Dispositivo nuevo(String rol, {bool web = false}) {
    final d = _Dispositivo(rol, web ? servidor.puertoParaWeb : servidor.puerto, web: web);
    dispositivos.add(d);
    return d;
  }

  setUp(() async {
    servidor = ServidorTacos(negocio: Negocio.inicial());
    await servidor.iniciar(direccion: InternetAddress.loopbackIPv4, puerto: 0, puertoWebSocket: 0);
  });

  tearDown(() async {
    for (final d in dispositivos) {
      d.cliente.cerrar();
    }
    dispositivos.clear();
    await servidor.detener();
  });

  Map<String, dynamic> pedido(Negocio n, String mesa) => {
        'etiqueta': mesa,
        'paraLlevar': false,
        'lineas': [LineaComanda(productoId: n.productos.first.id, nombre: '', precio: 0, cantidad: 3).toMap()],
      };

  test('móvil (TCP) envía una comanda y la ven escritorio (TCP) y web (WebSocket)', () async {
    final movil = nuevo('mesero');
    final escritorio = nuevo('cocinero');
    final web = nuevo('cocinero', web: true);
    await _hasta(() => movil.cliente.conectado && escritorio.cliente.conectado && web.cliente.conectado);

    final r = await movil.cliente.accion('enviarComanda', pedido(movil.replica!, '03'));
    expect(r.ok, isTrue);
    // El estado llega antes que la respuesta.
    expect(movil.replica!.cola.length, 1);

    await _hasta(() => escritorio.eventos.isNotEmpty && web.eventos.isNotEmpty);
    expect(escritorio.replica!.cola.single.etiqueta, '03');
    expect(web.replica!.cola.single.productos, 3);
    expect(web.eventos.single['evento'], 'comandaNueva');
    expect(movil.eventos, isEmpty); // quien envía no se avisa a sí mismo

    // La web contesta: el cambio llega de regreso al móvil.
    final c = web.replica!.cola.single;
    final avance = {'cuentaId': c.cuentaId, 'comandaId': c.id, 'desde': 'pendiente'};
    expect((await web.cliente.accion('avanzar', avance)).ok, isTrue);
    await _hasta(() => movil.replica!.cola.single.estado == EstadoComanda.preparando);

    // El escritorio llega tarde con el estado viejo: se rechaza.
    expect((await escritorio.cliente.accion('avanzar', avance)).ok, isFalse);
  });

  test('dos meseros piden la misma mesa a la vez: una sola cuenta', () async {
    final a = nuevo('mesero');
    final b = nuevo('mesero', web: true);
    await _hasta(() => a.cliente.conectado && b.cliente.conectado);
    await Future.wait([
      a.cliente.accion('enviarComanda', pedido(a.replica!, '01')),
      b.cliente.accion('enviarComanda', pedido(b.replica!, '01')),
    ]);
    expect(servidor.negocio.cuentasAbiertas.length, 1);
    expect(servidor.negocio.cuentaDeMesa('01')!.comandas.length, 2);
  });

  test('administración exige PIN y el PIN no viaja en el estado', () async {
    final d = nuevo('mesero');
    await _hasta(() => d.cliente.conectado);
    expect((await d.cliente.accion('cerrarDia')).ok, isFalse);
    expect((await d.cliente.accion('verificarPin', {'pin': '0000'})).ok, isFalse);
    expect((await d.cliente.accion('verificarPin', {'pin': '1234'})).ok, isTrue);
    expect((await d.cliente.accion('cerrarDia')).ok, isTrue);
    expect(d.replica!.pinHash, isEmpty); // el PIN cifrado tampoco sale del servidor
  });

  test('un mensaje basura no tumba el servidor', () async {
    final intruso = await Socket.connect(InternetAddress.loopbackIPv4, servidor.puerto);
    intruso.write('esto no es json\n[1,2,3]\n');
    await intruso.flush();
    final d = nuevo('mesero');
    await _hasta(() => d.cliente.conectado);
    intruso.destroy();
  });

  test('si el servidor se reinicia, el cliente se reconecta solo', () async {
    final d = nuevo('cocinero');
    await _hasta(() => d.cliente.conectado);
    final puerto = servidor.puerto;
    await servidor.detener();
    await _hasta(() => !d.cliente.conectado);
    expect((await d.cliente.accion('avanzar')).ok, isFalse);

    servidor = ServidorTacos(negocio: Negocio.inicial());
    await servidor.iniciar(direccion: InternetAddress.loopbackIPv4, puerto: puerto, puertoWebSocket: 0);
    await _hasta(() => d.cliente.conectado);
  });

  test('cada sitio recibe solo sus fragmentos; el historial llega al entrar con PIN', () async {
    final demo = Negocio(demo: true);
    await servidor.detener();
    servidor = ServidorTacos(negocio: demo);
    await servidor.iniciar(direccion: InternetAddress.loopbackIPv4, puerto: 0, puertoWebSocket: 0);

    final cocina = nuevo('cocinero');
    final mesero = nuevo('mesero', web: true);
    await _hasta(() => cocina.cliente.conectado && mesero.cliente.conectado);

    // Cocina: solo la cola, sin cuentas ni menú.
    expect(cocina.replica!.cola.length, demo.cola.length);
    expect(cocina.replica!.cuentasAbiertas, isEmpty);
    expect(cocina.replica!.productos, isEmpty);
    // Mesero: cuentas abiertas y menú activo, sin historial ni ocultos.
    expect(mesero.replica!.cuentasAbiertas.length, demo.cuentasAbiertas.length);
    expect(mesero.replica!.productos.every((p) => p.activo), isTrue);
    expect(mesero.replica!.reporte.ventas, 0);

    // Con el PIN llega el historial y el producto oculto.
    expect((await mesero.cliente.accion('verificarPin', {'pin': '1234'})).ok, isTrue);
    await _hasta(() => mesero.replica!.reporte.ventas == demo.reporte.ventas);
    expect(mesero.replica!.productos.length, demo.productos.length);
    // Al salir de administración vuelve a la vista reducida.
    await mesero.cliente.accion('salirAdmin');
    await _hasta(() => mesero.replica!.reporte.ventas == 0);
  });

  test('con base de datos: lo guardado sobrevive a reiniciar el servidor', () async {
    await servidor.detener();
    final base = AlmacenSqlite.enMemoria();
    final inicial = Negocio.inicial();
    base.guardar(inicial.todoComoCambios(), inicial);
    inicial.tomarCambios();
    servidor = ServidorTacos(negocio: inicial, almacen: base);
    await servidor.iniciar(direccion: InternetAddress.loopbackIPv4, puerto: 0, puertoWebSocket: 0);

    final d = nuevo('mesero');
    await _hasta(() => d.cliente.conectado);
    expect((await d.cliente.accion('enviarComanda', pedido(d.replica!, '05'))).ok, isTrue);
    d.cliente.cerrar();
    await servidor.detener();

    // "Reinicio": un servidor nuevo parte de lo que hay en la base.
    final recuperado = base.cargar()!;
    expect(recuperado.cuentaDeMesa('05')!.comandas.length, 1);
    base.cerrar();
  });

  test('el servidor hace el corte automático y avisa a los dispositivos', () async {
    await servidor.detener();
    final n = Negocio.inicial()
      ..horaCorte = '03:00'
      ..inicioJornada = DateTime(2026, 12, 1, 18);
    servidor = ServidorTacos(negocio: n);
    await servidor.iniciar(direccion: InternetAddress.loopbackIPv4, puerto: 0, puertoWebSocket: 0);

    final d = nuevo('mesero');
    await _hasta(() => d.cliente.conectado);
    await d.cliente.accion('enviarComanda', pedido(d.replica!, '01'));
    for (var i = 0; i < 3; i++) {
      final c = d.replica!.cuentaDeMesa('01')!.comandas.single;
      await d.cliente.accion('avanzar', {'cuentaId': c.cuentaId, 'comandaId': c.id, 'desde': c.estado.name});
    }
    final cuenta = d.replica!.cuentaDeMesa('01')!;
    await d.cliente.accion('cobrar', {'cuentaId': cuenta.id, 'metodo': 'tarjeta', 'recibido': 0, 'total': cuenta.total});
    await d.cliente.accion('verificarPin', {'pin': '1234'});

    expect(servidor.revisarCorte(DateTime(2026, 12, 2, 3, 5)), isTrue);
    await _hasta(() => d.replica!.cierres.length == 1);
    expect(d.replica!.cierres.single.automatico, isTrue);
    expect(d.replica!.reporte.ventas, 0);
  });
}
