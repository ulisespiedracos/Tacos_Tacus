// Servidor de Tacos Tacus.
//
//   dart run bin/servidor.dart                 TCP 4040 y WebSocket 4041
//   dart run bin/servidor.dart --demo          con mesas y comandas de ejemplo
//   dart run bin/servidor.dart --puerto=5000 --puerto-web=5001
//   dart run bin/servidor.dart --reiniciar     descarta el estado guardado
import 'dart:convert';
import 'dart:io';

import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/protocolo.dart';
import 'package:tacos/red/servidor_tacos.dart';

Future<void> main(List<String> args) async {
  int opcion(String nombre, int porDefecto) {
    final prefijo = '--$nombre=';
    return int.tryParse(args.where((a) => a.startsWith(prefijo)).map((a) => a.substring(prefijo.length)).firstOrNull ?? '') ?? porDefecto;
  }

  final puerto = opcion('puerto', puertoTcp);
  final puertoWebSocket = opcion('puerto-web', puertoWeb);
  final demo = args.contains('--demo');
  // La demostración no pisa los datos reales.
  final archivo = File(demo ? 'datos_servidor_demo.json' : 'datos_servidor.json');
  final bitacora = File('registro_comunicacion.log');

  void registrar(String texto) {
    final linea = '${DateTime.now().toIso8601String().substring(11, 23)}  $texto';
    stdout.writeln(linea);
    bitacora.writeAsStringSync('$linea\n', mode: FileMode.append);
  }

  Negocio negocio;
  if (archivo.existsSync() && !args.contains('--reiniciar')) {
    try {
      negocio = Negocio.desdeMapa(jsonDecode(archivo.readAsStringSync()) as Map<String, dynamic>);
      registrar('SERVIDOR estado recuperado de ${archivo.path}');
    } on Object catch (e) {
      stderr.writeln('No se pudo leer ${archivo.path}: $e\nUsa --reiniciar para empezar de cero.');
      exit(1);
    }
  } else {
    negocio = demo ? Negocio(demo: true) : Negocio.inicial();
  }

  final servidor = ServidorTacos(negocio: negocio, registro: registrar, archivo: archivo);
  try {
    await servidor.iniciar(puerto: puerto, puertoWebSocket: puertoWebSocket);
  } on SocketException catch (e) {
    stderr.writeln('No se pudo abrir el puerto $puerto o $puertoWebSocket: ${e.message}. ¿Ya hay otro servidor corriendo?');
    exit(1);
  }

  stdout.writeln('\nEn la app (móvil, escritorio o web) escribe una de estas direcciones:');
  for (final interfaz in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final d in interfaz.addresses) {
      stdout.writeln('  ${d.address}   (${interfaz.name})');
    }
  }
  stdout.writeln('  localhost   (escritorio o navegador en esta computadora)');
  stdout.writeln('  10.0.2.2    (emulador de Android en esta computadora)');
  stdout.writeln('\nCtrl+C para detener.\n');
}
