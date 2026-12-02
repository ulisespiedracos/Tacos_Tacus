// Servidor de Tacos Tacus (sitio S1).
//
//   dart run bin/servidor.dart                  TCP 4040 y WebSocket 4041, datos reales
//   dart run bin/servidor.dart --demo           con mesas y comandas de ejemplo
//   dart run bin/servidor.dart --reiniciar      empieza de cero (borra la base)
//   dart run bin/servidor.dart --puerto=5000 --puerto-web=5001
//   dart run bin/servidor.dart --respaldos=D:\copias    carpeta del sitio S5
//   dart run bin/servidor.dart --restaurar=D:\copias\tacos_20261201_220000.db
import 'dart:io';

import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/protocolo.dart';
import 'package:tacos_servidor/almacen_sqlite.dart';
import 'package:tacos_servidor/servidor_tacos.dart';

Future<void> main(List<String> args) async {
  String? opcion(String nombre) {
    final prefijo = '--$nombre=';
    return args.where((a) => a.startsWith(prefijo)).map((a) => a.substring(prefijo.length)).firstOrNull;
  }

  final puerto = int.tryParse(opcion('puerto') ?? '') ?? puertoTcp;
  final puertoWebSocket = int.tryParse(opcion('puerto-web') ?? '') ?? puertoWeb;
  final demo = args.contains('--demo');
  // La demostración no pisa los datos reales.
  final rutaBase = demo ? 'tacos_demo.db' : 'tacos.db';
  final carpetaRespaldo = opcion('respaldos') ?? 'respaldos';
  final bitacora = File('registro_comunicacion.log');

  void registrar(String texto) {
    final linea = '${DateTime.now().toIso8601String().substring(11, 23)}  $texto';
    stdout.writeln(linea);
    bitacora.writeAsStringSync('$linea\n', mode: FileMode.append);
  }

  final restaurar = opcion('restaurar');
  if (restaurar != null) {
    try {
      AlmacenSqlite.restaurar(restaurar, rutaBase);
      registrar('RESPALDO     base restaurada desde $restaurar (la anterior quedó como $rutaBase.anterior)');
    } on Object catch (e) {
      stderr.writeln('No se pudo restaurar: $e');
      exit(1);
    }
  } else if (args.contains('--reiniciar')) {
    for (final f in [rutaBase, '$rutaBase-journal']) {
      if (File(f).existsSync()) File(f).deleteSync();
    }
  }

  final almacen = AlmacenSqlite.abrir(rutaBase);
  var negocio = almacen.cargar();
  if (negocio != null) {
    registrar('SERVIDOR     estado recuperado de $rutaBase');
  } else {
    negocio = demo ? Negocio(demo: true) : Negocio.inicial();
    almacen.guardar(negocio.todoComoCambios(), negocio);
    negocio.tomarCambios(); // ya se guardó todo
    registrar('SERVIDOR     base nueva creada en $rutaBase');
  }

  final servidor = ServidorTacos(negocio: negocio, registro: registrar, almacen: almacen, carpetaRespaldo: carpetaRespaldo);
  try {
    await servidor.iniciar(puerto: puerto, puertoWebSocket: puertoWebSocket);
  } on SocketException catch (e) {
    stderr.writeln('No se pudo abrir el puerto $puerto o $puertoWebSocket: ${e.message}. ¿Ya hay otro servidor corriendo?');
    exit(1);
  }
  servidor.respaldar(); // copia al arrancar

  stdout.writeln('\nEn la app (móvil, escritorio o web) escribe una de estas direcciones:');
  for (final interfaz in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final d in interfaz.addresses) {
      stdout.writeln('  ${d.address}   (${interfaz.name})');
    }
  }
  stdout.writeln('  localhost   (escritorio o navegador en esta computadora)');
  stdout.writeln('  10.0.2.2    (emulador de Android en esta computadora)');
  stdout.writeln('\nBase de datos: $rutaBase · Respaldos en: $carpetaRespaldo');
  stdout.writeln('Ctrl+C para detener.\n');
}
