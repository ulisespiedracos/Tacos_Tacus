import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tacos/models/comandamodel.dart';
import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/canal_tcp.dart' as tcp;
import 'package:tacos/red/canal_ws.dart' as ws;
import 'package:tacos/red/cliente_tacos.dart';
import 'package:tacos/red/servidor_tacos.dart';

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
    expect(d.replica!.pin, isEmpty);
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
}
