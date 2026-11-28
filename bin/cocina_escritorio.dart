// Cliente de escritorio por consola: pantalla de cocina conectada por socket TCP.
//
//   dart run bin/cocina_escritorio.dart                  servidor en esta computadora
//   dart run bin/cocina_escritorio.dart 192.168.1.20     servidor en otra
//
// Escribe el número de una comanda y Enter para avanzar su estado.
import 'dart:convert';
import 'dart:io';

import 'package:tacos/nucleo/negocio.dart';
import 'package:tacos/red/cliente_tacos.dart';

Future<void> main(List<String> args) async {
  var negocio = Negocio();

  void mostrar() {
    stdout.writeln('\n===== COCINA · ${negocio.cola.length} en cola =====');
    for (final c in negocio.cola) {
      final productos = c.lineas.map((l) => '${l.cantidad} x ${l.nombre}${l.notas.isEmpty ? '' : ' (${l.notas})'}').join(', ');
      stdout.writeln('#${c.numero}  ${c.paraLlevar ? 'Llevar' : 'Mesa'} ${c.etiqueta}  [${c.estado.name}]  $productos');
    }
    stdout.writeln('Número de comanda para avanzarla:');
  }

  final cliente = ClienteTacos(
    host: args.firstOrNull ?? 'localhost',
    rol: 'cocinero',
    plataforma: 'escritorio ${Platform.operatingSystem}',
    alRecibirEstado: (estado) {
      negocio = Negocio.desdeMapa(estado);
      mostrar();
    },
    alRecibirEvento: (e) => stdout.writeln('>>> ${e['evento']}: #${e['numero']} ${e['titulo']}'),
    alCambiarConexion: (conectado) => stdout.writeln(conectado ? 'Conectado al servidor.' : 'Sin conexión. Reintentando…'),
  );
  stdout.writeln('Conectando con ${cliente.host}:${cliente.puerto}…');
  await cliente.conectar();

  await for (final linea in stdin.transform(utf8.decoder).transform(const LineSplitter())) {
    final numero = int.tryParse(linea.trim().replaceFirst('#', ''));
    final comanda = negocio.cola.where((c) => c.numero == numero).firstOrNull;
    if (comanda == null) {
      stdout.writeln('No hay una comanda en cola con ese número.');
      continue;
    }
    // La cocina avanza hasta "listo"; entregar le corresponde al mesero.
    if (comanda.estado.name == 'listo') {
      stdout.writeln('Ya está lista: espera a que el mesero la entregue.');
      continue;
    }
    final r = await cliente.accion('avanzar', {'cuentaId': comanda.cuentaId, 'comandaId': comanda.id, 'desde': comanda.estado.name});
    if (!r.ok) stdout.writeln('Rechazado: ${r.error}');
  }
  cliente.cerrar();
}
