/// Reglas del negocio en Dart puro (sin Flutter).
///
/// El servidor tiene la instancia autoritativa; cada celular guarda una réplica
/// que reconstruye con el estado que el servidor envía por el socket. En modo
/// demostración la app usa una instancia local.
library;

import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/comandamodel.dart';
import '../models/cuentamodel.dart';
import '../models/productomodel.dart';

/// Resumen del día para la pantalla de reportes.
class ReporteDia {
  const ReporteDia({
    required this.ventas,
    required this.efectivo,
    required this.tarjeta,
    required this.cuentas,
    required this.ranking,
    required this.cancelaciones,
    required this.montoCancelado,
  });

  final double ventas;
  final double efectivo;
  final double tarjeta;
  final int cuentas;
  final List<MapEntry<String, int>> ranking;
  final int cancelaciones;
  final double montoCancelado;

  double get ticketPromedio => cuentas == 0 ? 0 : ventas / cuentas;
}

/// Resumen guardado al cerrar un día de ventas (relación CIERRE_DIA).
class CierreDia {
  const CierreDia({
    required this.id,
    required this.fecha,
    required this.cerradoEn,
    required this.automatico,
    required this.ventas,
    required this.efectivo,
    required this.tarjeta,
    required this.cuentas,
    required this.cancelaciones,
    required this.montoCancelado,
  });

  final int id;
  final String fecha; // aaaa-mm-dd de la jornada
  final DateTime cerradoEn;
  final bool automatico;
  final double ventas;
  final double efectivo;
  final double tarjeta;
  final int cuentas;
  final int cancelaciones;
  final double montoCancelado;

  Map<String, dynamic> toMap() => {
        'id': id,
        'fecha': fecha,
        'cerradoEn': cerradoEn.toIso8601String(),
        'automatico': automatico,
        'ventas': ventas,
        'efectivo': efectivo,
        'tarjeta': tarjeta,
        'cuentas': cuentas,
        'cancelaciones': cancelaciones,
        'montoCancelado': montoCancelado,
      };

  factory CierreDia.fromMap(Map<String, dynamic> m) => CierreDia(
        id: m['id'],
        fecha: m['fecha'],
        cerradoEn: DateTime.parse(m['cerradoEn']),
        automatico: m['automatico'] == true || m['automatico'] == 1,
        ventas: (m['ventas'] as num).toDouble(),
        efectivo: (m['efectivo'] as num).toDouble(),
        tarjeta: (m['tarjeta'] as num).toDouble(),
        cuentas: m['cuentas'],
        cancelaciones: m['cancelaciones'],
        montoCancelado: (m['montoCancelado'] as num).toDouble(),
      );
}

/// Lo que cambió desde la última vez que se pidió: lo que hay que guardar en disco.
class Cambios {
  Cambios({
    this.cuentas = const [],
    this.productos = const [],
    this.cierres = const [],
    this.config = false,
    this.interno = false,
  });

  final List<Cuenta> cuentas;
  final List<Producto> productos;
  final List<CierreDia> cierres;
  final bool config;
  final bool interno;

  bool get vacio => cuentas.isEmpty && productos.isEmpty && cierres.isEmpty && !config && !interno;
}

/// Resultado de una acción. [evento] avisa a los demás procesos de algo que
/// requiere su atención (comanda nueva o lista).
class Resultado {
  const Resultado.exito([this.datos = const {}, this.evento])
      : ok = true,
        error = null;
  const Resultado.fallo(this.error)
      : ok = false,
        datos = const {},
        evento = null;

  final bool ok;
  final String? error;
  final Map<String, dynamic> datos;
  final Map<String, dynamic>? evento;
}

class Negocio {
  Negocio({bool demo = false}) {
    if (demo) {
      _sembrarDemo();
    }
  }

  /// Negocio nuevo para el servidor: menú inicial y todas las mesas libres.
  factory Negocio.inicial() => Negocio().._sembrarMenu();

  // --- configuración (administración) ---
  int numeroMesas = 6;
  String pinHash = hashPin('1234');
  String horaCorte = '03:00';
  bool diaCerrado = false;

  // --- datos ---
  final List<Producto> _productos = [];
  final Map<String, Cuenta> _abiertas = {}; // clave: id de cuenta
  final List<Cuenta> _cerradas = [];
  int _siguienteComanda = 1;
  int _siguienteTicket = 1;
  int _siguienteId = 1;

  /// El PIN se guarda cifrado (SHA-256 con sal fija) y nunca sale del servidor.
  static String hashPin(String pin) => sha256.convert(utf8.encode('tacos-tacus:$pin')).toString();

  // --- cierres de día y jornada ---
  final List<CierreDia> cierres = [];

  /// Inicio de la jornada de ventas actual. El corte automático la cierra
  /// cuando pasa la hora de corte después de este momento.
  DateTime inicioJornada = DateTime.now();

  // --- registro de cambios pendientes de guardar ---
  final Set<String> _cuentasSucias = {};
  final Set<String> _productosSucios = {};
  bool _configSucia = false;
  bool _internoSucio = false;
  final List<CierreDia> _cierresNuevos = [];

  // Cola de cocina de una réplica que solo recibió ese fragmento (sitio S2).
  List<Comanda>? _colaPropia;

  // Ventas previas del día. Solo las usa la demostración.
  double _baseEfectivo = 0;
  double _baseTarjeta = 0;
  int _baseCuentas = 0;
  int _baseCancelaciones = 0;
  double _baseCancelado = 0;
  final Map<String, int> _baseRanking = {};

  String _id() => 'x${_siguienteId++}';

  // ============================================================ consultas
  List<Producto> get productos => List.unmodifiable(_productos);
  List<Producto> get productosActivos => _productos.where((p) => p.activo).toList();
  int get ocultos => _productos.where((p) => !p.activo).length;
  List<String> get categorias => productosActivos.map((p) => p.categoria).toSet().toList();

  List<Cuenta> get cuentasAbiertas => _abiertas.values.toList();
  List<Cuenta> get cuentasParaLlevar => _abiertas.values.where((c) => c.paraLlevar).toList();
  Cuenta? cuentaPorId(String id) => _abiertas[id];

  Cuenta? cuentaDeMesa(String mesa) {
    for (final c in _abiertas.values) {
      if (!c.paraLlevar && c.etiqueta == mesa) return c;
    }
    return null;
  }

  /// Cola de cocina: comandas en curso por orden de llegada.
  List<Comanda> get cola {
    final propia = _colaPropia;
    if (propia != null) return List.of(propia);
    final lista = <Comanda>[for (final c in _abiertas.values) ...c.comandas.where((x) => x.enCurso)];
    lista.sort((a, b) => a.numero.compareTo(b.numero));
    return lista;
  }

  /// No se cobra mientras haya comandas en curso (arco inhibidor de tc).
  bool puedeCobrar(Cuenta cuenta) => cuenta.comandas.any((c) => c.estado != EstadoComanda.cancelada) && !cuenta.hayComandasEnCurso;

  /// Cancelar la cuenta se bloquea si hay comandas en preparación (inhibidor de tx).
  bool puedeCancelarCuenta(Cuenta cuenta) => !cuenta.hayPreparando;

  ReporteDia get reporte {
    var efectivo = _baseEfectivo;
    var tarjeta = _baseTarjeta;
    var cuentas = _baseCuentas;
    var cancelaciones = _baseCancelaciones;
    var cancelado = _baseCancelado;
    final conteo = Map<String, int>.of(_baseRanking);

    for (final c in _cerradas.where((c) => c.estado == EstadoCuenta.pagada)) {
      cuentas++;
      if (c.metodo == MetodoPago.efectivo) {
        efectivo += c.total;
      } else {
        tarjeta += c.total;
      }
    }
    // Ranking y cancelaciones salen de todas las comandas del día.
    for (final cuenta in [..._cerradas, ..._abiertas.values]) {
      for (final com in cuenta.comandas) {
        if (com.estado == EstadoComanda.cancelada) {
          cancelaciones++;
          cancelado += com.total;
        } else if (cuenta.estado == EstadoCuenta.pagada) {
          for (final l in com.lineas) {
            conteo[l.nombre] = (conteo[l.nombre] ?? 0) + l.cantidad;
          }
        }
      }
    }
    final ranking = conteo.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return ReporteDia(
      ventas: efectivo + tarjeta,
      efectivo: efectivo,
      tarjeta: tarjeta,
      cuentas: cuentas,
      ranking: ranking.take(3).toList(),
      cancelaciones: cancelaciones,
      montoCancelado: cancelado,
    );
  }

  /// Cancelaciones registradas, con su motivo.
  List<({String titulo, String detalle, double monto})> get cancelacionesSesion {
    final lista = <({String titulo, String detalle, double monto})>[];
    for (final cuenta in [..._cerradas, ..._abiertas.values]) {
      if (cuenta.estado == EstadoCuenta.cancelada) {
        lista.add((titulo: 'Cuenta ${cuenta.titulo}', detalle: cuenta.motivoCancelacion ?? '', monto: cuenta.total));
      } else {
        for (final c in cuenta.comandas.where((c) => c.estado == EstadoComanda.cancelada)) {
          lista.add((titulo: 'Comanda #${c.numero.toString().padLeft(3, '0')} · ${cuenta.titulo}', detalle: 'Cancelada antes de prepararse', monto: c.total));
        }
      }
    }
    return lista;
  }

  // ============================================================= acciones
  static const accionesAdmin = {
    'guardarProducto',
    'alternarProducto',
    'cambiarNumeroMesas',
    'cambiarHoraCorte',
    'cambiarPin',
    'cerrarDia',
    'abrirDiaNuevo',
  };

  /// Punto único de entrada para cambiar el estado. El servidor ejecuta las
  /// acciones una por una, así que dos celulares nunca las intercalan.
  Resultado ejecutar(String accion, Map<String, dynamic> d) {
    try {
      final r = _despachar(accion, d);
      if (r.ok) _internoSucio = true; // los contadores avanzan con cada cambio
      return r;
    } on TypeError {
      return const Resultado.fallo('Datos incompletos o con formato incorrecto.');
    } on FormatException {
      return const Resultado.fallo('Datos incompletos o con formato incorrecto.');
    }
  }

  Resultado _despachar(String accion, Map<String, dynamic> d) {
    {
      return switch (accion) {
        'enviarComanda' => _enviarComanda(d),
        'editarComanda' => _editarComanda(d),
        'cancelarComanda' => _cancelarComanda(d),
        'avanzar' => _avanzar(d),
        'cobrar' => _cobrar(d),
        'cancelarCuenta' => _cancelarCuenta(d),
        'guardarProducto' => _guardarProducto(d),
        'alternarProducto' => _alternarProducto(d),
        'cambiarNumeroMesas' => _cambiarNumeroMesas(d),
        'cambiarHoraCorte' => _cambiarHoraCorte(d),
        'cambiarPin' => _cambiarPin(d),
        'cerrarDia' => _cerrarDia(),
        'abrirDiaNuevo' => _abrirDiaNuevo(),
        'verificarPin' => hashPin('${d['pin']}') == pinHash ? const Resultado.exito() : const Resultado.fallo('PIN incorrecto.'),
        _ => Resultado.fallo('Acción desconocida: $accion'),
      };
    }
  }

  /// Convierte las líneas recibidas usando el precio y nombre del menú propio:
  /// el cliente no decide cuánto cuesta un producto. [previas] conserva el
  /// precio ya pactado de las líneas que se están editando.
  List<LineaComanda>? _lineas(List<dynamic> crudas, [List<LineaComanda> previas = const []]) {
    final lista = <LineaComanda>[];
    for (final cruda in crudas) {
      final l = LineaComanda.fromMap(Map<String, dynamic>.from(cruda as Map));
      if (l.cantidad < 1) return null;
      final previa = previas.where((p) => p.productoId == l.productoId).firstOrNull;
      if (previa != null) {
        lista.add(previa.copyWith(cantidad: l.cantidad, notas: l.notas));
        continue;
      }
      final producto = _productos.where((p) => p.id == l.productoId && p.activo).firstOrNull;
      if (producto == null) return null;
      lista.add(LineaComanda(productoId: producto.id, nombre: producto.nombre, precio: producto.precio, cantidad: l.cantidad, notas: l.notas));
    }
    return lista.isEmpty ? null : lista;
  }

  /// Envía una comanda. Si no se indica cuenta, abre la de la mesa (o la
  /// reutiliza) en la misma operación: una mesa solo tiene una cuenta abierta.
  Resultado _enviarComanda(Map<String, dynamic> d) {
    final lineas = _lineas(d['lineas'] as List);
    if (lineas == null) return const Resultado.fallo('La comanda está vacía o tiene un producto que ya no está disponible.');

    Cuenta? cuenta;
    final cuentaId = d['cuentaId'] as String?;
    if (cuentaId != null) {
      cuenta = _abiertas[cuentaId];
      if (cuenta == null) return const Resultado.fallo('La cuenta ya se cerró.');
    } else {
      final etiqueta = (d['etiqueta'] as String).trim();
      final paraLlevar = d['paraLlevar'] as bool;
      if (etiqueta.isEmpty) return const Resultado.fallo('Falta la mesa o el nombre.');
      if (!paraLlevar) cuenta = cuentaDeMesa(etiqueta);
      cuenta ??= Cuenta(id: _id(), etiqueta: etiqueta, paraLlevar: paraLlevar, abiertaEn: DateTime.now());
    }

    final comanda = Comanda(
      id: _id(),
      numero: _siguienteComanda++,
      cuentaId: cuenta.id,
      etiqueta: cuenta.etiqueta,
      paraLlevar: cuenta.paraLlevar,
      estado: EstadoComanda.pendiente,
      creada: DateTime.now(),
      lineas: lineas,
    );
    _abiertas[cuenta.id] = cuenta.copyWith(comandas: [...cuenta.comandas, comanda]);
    _cuentasSucias.add(cuenta.id);
    return Resultado.exito(
      {'cuentaId': cuenta.id, 'numero': comanda.numero},
      {'evento': 'comandaNueva', 'numero': comanda.numero, 'titulo': cuenta.titulo},
    );
  }

  (Cuenta, int)? _buscar(Map<String, dynamic> d) {
    final cuenta = _abiertas[d['cuentaId'] as String];
    if (cuenta == null) return null;
    final i = cuenta.comandas.indexWhere((c) => c.id == d['comandaId']);
    return i < 0 ? null : (cuenta, i);
  }

  void _reemplazar(Cuenta cuenta, int i, Comanda nueva) {
    _abiertas[cuenta.id] = cuenta.copyWith(comandas: List.of(cuenta.comandas)..[i] = nueva);
    _cuentasSucias.add(cuenta.id);
  }

  Resultado _editarComanda(Map<String, dynamic> d) {
    final encontrada = _buscar(d);
    if (encontrada == null) return const Resultado.fallo('La comanda ya no existe.');
    final (cuenta, i) = encontrada;
    final comanda = cuenta.comandas[i];
    if (comanda.estado != EstadoComanda.pendiente) {
      return const Resultado.fallo('Cocina ya empezó esta comanda: no se puede editar.');
    }
    final lineas = _lineas(d['lineas'] as List, comanda.lineas);
    if (lineas == null) return const Resultado.fallo('La comanda está vacía o tiene un producto no disponible.');
    _reemplazar(cuenta, i, comanda.copyWith(lineas: lineas));
    return Resultado.exito({'cuentaId': cuenta.id});
  }

  Resultado _cancelarComanda(Map<String, dynamic> d) {
    final encontrada = _buscar(d);
    if (encontrada == null) return const Resultado.fallo('La comanda ya no existe.');
    final (cuenta, i) = encontrada;
    final comanda = cuenta.comandas[i];
    if (comanda.estado != EstadoComanda.pendiente) {
      return const Resultado.fallo('Cocina ya empezó esta comanda: no se puede cancelar.');
    }
    _reemplazar(cuenta, i, comanda.copyWith(estado: EstadoComanda.cancelada));
    return const Resultado.exito();
  }

  /// pendiente → preparando → listo (cocina) y listo → entregada (mesero).
  /// `desde` es el estado que veía quien pidió el cambio: si otro celular ya
  /// la movió, la acción se rechaza en lugar de avanzarla dos veces.
  Resultado _avanzar(Map<String, dynamic> d) {
    final encontrada = _buscar(d);
    if (encontrada == null) return const Resultado.fallo('La comanda ya no existe.');
    final (cuenta, i) = encontrada;
    final comanda = cuenta.comandas[i];
    if (comanda.estado.name != d['desde']) {
      return const Resultado.fallo('Otro dispositivo ya cambió esta comanda.');
    }
    final siguiente = switch (comanda.estado) {
      EstadoComanda.pendiente => EstadoComanda.preparando,
      EstadoComanda.preparando => EstadoComanda.listo,
      EstadoComanda.listo => EstadoComanda.entregada,
      _ => null,
    };
    if (siguiente == null) return const Resultado.fallo('La comanda ya terminó.');
    _reemplazar(
      cuenta,
      i,
      comanda.copyWith(estado: siguiente, entregadaEn: siguiente == EstadoComanda.entregada ? DateTime.now() : null),
    );
    return Resultado.exito(
      const {},
      siguiente == EstadoComanda.listo ? {'evento': 'comandaLista', 'numero': comanda.numero, 'titulo': cuenta.titulo} : null,
    );
  }

  Resultado _cobrar(Map<String, dynamic> d) {
    final cuenta = _abiertas[d['cuentaId'] as String];
    if (cuenta == null) return const Resultado.fallo('La cuenta ya se cerró.');
    if (!puedeCobrar(cuenta)) return const Resultado.fallo('Hay comandas sin entregar.');
    final metodo = MetodoPago.values.where((m) => m.name == d['metodo']).firstOrNull;
    if (metodo == null) return const Resultado.fallo('Método de pago no válido.');
    final recibido = (d['recibido'] as num).toDouble();
    // Si otro mesero agregó algo, el total que se mostró ya no es válido.
    final totalVisto = (d['total'] as num?)?.toDouble();
    if (totalVisto != null && totalVisto != cuenta.total) {
      return const Resultado.fallo('La cuenta cambió. Revisa el total antes de cobrar.');
    }
    if (metodo == MetodoPago.efectivo && recibido < cuenta.total) return const Resultado.fallo('El monto recibido no alcanza.');
    final pagada = cuenta.copyWith(
      estado: EstadoCuenta.pagada,
      metodo: metodo,
      recibido: metodo == MetodoPago.efectivo ? recibido : cuenta.total,
      ticket: _siguienteTicket++,
      cerradaEn: DateTime.now(),
    );
    _abiertas.remove(cuenta.id);
    _cerradas.add(pagada);
    _cuentasSucias.add(cuenta.id);
    return Resultado.exito({'cuenta': pagada.toMap()});
  }

  /// Cancela la cuenta y sus comandas pendientes o listas (reinicio de tx).
  Resultado _cancelarCuenta(Map<String, dynamic> d) {
    final cuenta = _abiertas[d['cuentaId'] as String];
    if (cuenta == null) return const Resultado.fallo('La cuenta ya se cerró.');
    if (!puedeCancelarCuenta(cuenta)) return const Resultado.fallo('Hay comandas en preparación.');
    final motivo = (d['motivo'] as String).trim();
    if (motivo.isEmpty) return const Resultado.fallo('El motivo es obligatorio.');
    _abiertas.remove(cuenta.id);
    _cuentasSucias.add(cuenta.id);
    _cerradas.add(cuenta.copyWith(
      estado: EstadoCuenta.cancelada,
      comandas: [for (final c in cuenta.comandas) c.enCurso ? c.copyWith(estado: EstadoComanda.cancelada) : c],
      motivoCancelacion: motivo,
      cerradaEn: DateTime.now(),
    ));
    return const Resultado.exito();
  }

  // ------------------------------------------------------ administración
  Resultado _guardarProducto(Map<String, dynamic> d) {
    final nombre = (d['nombre'] as String).trim();
    final categoria = (d['categoria'] as String).trim();
    final precio = (d['precio'] as num).toDouble();
    if (nombre.isEmpty || categoria.isEmpty || precio <= 0) return const Resultado.fallo('Nombre, categoría y precio son obligatorios.');
    final i = _productos.indexWhere((p) => p.id == d['id']);
    if (i >= 0) {
      _productos[i] = Producto(id: _productos[i].id, nombre: nombre, precio: precio, categoria: categoria, activo: _productos[i].activo);
      _productosSucios.add(_productos[i].id);
    } else {
      _productos.add(Producto(id: _id(), nombre: nombre, precio: precio, categoria: categoria));
      _productosSucios.add(_productos.last.id);
    }
    return const Resultado.exito();
  }

  /// "Ocultar" desactiva el producto; no se borra para conservar el historial.
  Resultado _alternarProducto(Map<String, dynamic> d) {
    final i = _productos.indexWhere((p) => p.id == d['id']);
    if (i < 0) return const Resultado.fallo('El producto no existe.');
    final p = _productos[i];
    _productos[i] = Producto(id: p.id, nombre: p.nombre, precio: p.precio, categoria: p.categoria, activo: !p.activo);
    _productosSucios.add(p.id);
    return const Resultado.exito();
  }

  Resultado _cambiarNumeroMesas(Map<String, dynamic> d) {
    final n = (d['numero'] as int).clamp(1, 30);
    final ocupada = cuentasAbiertas.any((c) => !c.paraLlevar && (int.tryParse(c.etiqueta) ?? 0) > n);
    if (ocupada) return const Resultado.fallo('No se puede quitar una mesa ocupada.');
    numeroMesas = n;
    _configSucia = true;
    return const Resultado.exito();
  }

  Resultado _cambiarHoraCorte(Map<String, dynamic> d) {
    final hora = d['hora'] as String;
    if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(hora)) return const Resultado.fallo('La hora debe tener el formato HH:MM.');
    horaCorte = hora;
    _configSucia = true;
    return const Resultado.exito();
  }

  Resultado _cambiarPin(Map<String, dynamic> d) {
    final nuevo = d['pin'] as String;
    if (!RegExp(r'^\d{4}$').hasMatch(nuevo)) return const Resultado.fallo('El PIN debe tener 4 dígitos.');
    pinHash = hashPin(nuevo);
    _configSucia = true;
    return const Resultado.exito();
  }

  /// Cierra el día: guarda el resumen y deja los contadores en cero.
  Resultado _cerrarDia() {
    _archivarJornada(DateTime.now(), automatico: false);
    return const Resultado.exito();
  }

  void _archivarJornada(DateTime ahora, {required bool automatico}) {
    final r = reporte;
    final partes = horaCorte.split(':');
    final corte = Duration(hours: int.parse(partes[0]), minutes: int.parse(partes[1]));
    final jornada = inicioJornada.subtract(corte);
    final cierre = CierreDia(
      id: (cierres.isEmpty ? 0 : cierres.last.id) + 1,
      fecha: '${jornada.year}-${jornada.month.toString().padLeft(2, '0')}-${jornada.day.toString().padLeft(2, '0')}',
      cerradoEn: ahora,
      automatico: automatico,
      ventas: r.ventas,
      efectivo: r.efectivo,
      tarjeta: r.tarjeta,
      cuentas: r.cuentas,
      cancelaciones: r.cancelaciones,
      montoCancelado: r.montoCancelado,
    );
    cierres.add(cierre);
    _cierresNuevos.add(cierre);
    _cerradas.clear();
    _baseEfectivo = 0;
    _baseTarjeta = 0;
    _baseCuentas = 0;
    _baseCancelaciones = 0;
    _baseCancelado = 0;
    _baseRanking.clear();
    inicioJornada = ahora;
    diaCerrado = true;
    _configSucia = true;
    _internoSucio = true;
  }

  /// Cierra la jornada si ya pasó la hora de corte desde que empezó.
  /// Devuelve verdadero si hizo un cierre. Si no se vendió nada, solo avanza
  /// el inicio de la jornada. Las cuentas que sigan abiertas cuentan el día en
  /// que se paguen.
  bool corteAutomatico(DateTime ahora) {
    final partes = horaCorte.split(':');
    var corte = DateTime(ahora.year, ahora.month, ahora.day, int.parse(partes[0]), int.parse(partes[1]));
    if (corte.isAfter(ahora)) corte = corte.subtract(const Duration(days: 1));
    if (!corte.isAfter(inicioJornada)) return false;
    final r = reporte;
    if (r.cuentas == 0 && r.cancelaciones == 0) {
      inicioJornada = ahora;
      _internoSucio = true;
      return false;
    }
    _archivarJornada(ahora, automatico: true);
    return true;
  }

  Resultado _abrirDiaNuevo() {
    diaCerrado = false;
    _configSucia = true;
    return const Resultado.exito();
  }

  // ======================================================== serialización
  /// Estado completo. El PIN cifrado y los contadores solo se incluyen con
  /// [privado], para guardar en disco o respaldar; nunca se envían a los celulares.
  Map<String, dynamic> aMapa({bool privado = false}) => {
        ..._publico(),
        'productos': [for (final p in _productos) p.toMap()],
        'abiertas': [for (final c in _abiertas.values) c.toMap()],
        'cerradas': [for (final c in _cerradas) c.toMap()],
        ..._historial(),
        if (privado) ...{
          'pinHash': pinHash,
          'siguienteComanda': _siguienteComanda,
          'siguienteTicket': _siguienteTicket,
          'siguienteId': _siguienteId,
          'inicioJornada': inicioJornada.toIso8601String(),
        },
      };

  Map<String, dynamic> _publico() => {'numeroMesas': numeroMesas, 'horaCorte': horaCorte, 'diaCerrado': diaCerrado};

  Map<String, dynamic> _historial() => {
        'cierres': [for (final c in cierres) c.toMap()],
        'base': {
          'efectivo': _baseEfectivo,
          'tarjeta': _baseTarjeta,
          'cuentas': _baseCuentas,
          'cancelaciones': _baseCancelaciones,
          'cancelado': _baseCancelado,
          'ranking': _baseRanking,
        },
      };

  /// Fragmentos que guarda cada sitio (ver el esquema de asignación):
  ///  · cocina (S2): solo las comandas en curso con sus líneas.
  ///  · mesero (S3): menú activo, configuración pública, cuentas abiertas y sus comandas.
  ///  · administración (S4): lo del mesero y además productos ocultos y todo el historial.
  /// El PIN y los contadores internos no salen del servidor en ninguna vista.
  Map<String, dynamic> vista(String rol, {bool admin = false}) {
    if (rol == 'cocinero') {
      return {'perfil': 'cocina', 'cola': [for (final c in cola) c.toMap()]};
    }
    return {
      'perfil': admin ? 'administracion' : 'mesero',
      ..._publico(),
      'productos': [for (final p in _productos.where((p) => admin || p.activo)) p.toMap()],
      'abiertas': [for (final c in _abiertas.values) c.toMap()],
      if (admin) ...{
        'cerradas': [for (final c in _cerradas) c.toMap()],
        ..._historial(),
      },
    };
  }

  /// Nombres de los fragmentos que incluye cada vista (para el registro del servidor).
  static List<String> fragmentosDe(String rol, {bool admin = false}) {
    if (rol == 'cocinero') return const ['COMANDA_EN_CURSO', 'LINEA_EN_CURSO'];
    return [
      'PRODUCTO_ACTIVO', 'MESA', 'CONFIG_PUB', 'CUENTA_ABIERTA',
      'COMANDA_EN_CURSO', 'COMANDA_ABIERTA_TERM', 'LINEA_EN_CURSO', 'LINEA_ABIERTA_TERM',
      if (admin) ...['PRODUCTO_OCULTO', 'CUENTA_CERRADA', 'COMANDA_HIST', 'LINEA_HIST', 'PAGO', 'CIERRE_DIA'],
    ];
  }

  /// Entrega lo que cambió desde la última llamada, para guardarlo en disco.
  Cambios tomarCambios() {
    Cuenta? buscar(String id) => _abiertas[id] ?? _cerradas.where((c) => c.id == id).firstOrNull;
    final cambios = Cambios(
      cuentas: [for (final id in _cuentasSucias) ?buscar(id)],
      productos: [for (final id in _productosSucios) _productos.firstWhere((p) => p.id == id)],
      cierres: List.of(_cierresNuevos),
      config: _configSucia,
      interno: _internoSucio,
    );
    _cuentasSucias.clear();
    _productosSucios.clear();
    _cierresNuevos.clear();
    _configSucia = false;
    _internoSucio = false;
    return cambios;
  }

  /// Todo lo que hay, como cambios: sirve para llenar una base de datos vacía.
  Cambios todoComoCambios() => Cambios(
        cuentas: [..._abiertas.values, ..._cerradas],
        productos: List.of(_productos),
        cierres: List.of(cierres),
        config: true,
        interno: true,
      );

  /// Datos internos que se guardan aparte (contadores, ventas previas, jornada).
  Map<String, dynamic> internos() => {
        'siguienteComanda': _siguienteComanda,
        'siguienteTicket': _siguienteTicket,
        'siguienteId': _siguienteId,
        'inicioJornada': inicioJornada.toIso8601String(),
        'base': _historial()['base'],
      };

  /// Reconstruye desde un mapa completo o desde una vista parcial.
  factory Negocio.desdeMapa(Map<String, dynamic> m) {
    List<Map<String, dynamic>> lista(String clave) =>
        [for (final x in (m[clave] as List? ?? const [])) Map<String, dynamic>.from(x as Map)];
    final base = Map<String, dynamic>.from((m['base'] as Map?) ?? const {});
    final n = Negocio()
      ..numeroMesas = m['numeroMesas'] ?? 6
      ..horaCorte = m['horaCorte'] ?? '03:00'
      ..diaCerrado = m['diaCerrado'] ?? false
      ..pinHash = m['pinHash'] ?? ''
      .._siguienteComanda = m['siguienteComanda'] ?? 1
      .._siguienteTicket = m['siguienteTicket'] ?? 1
      .._siguienteId = m['siguienteId'] ?? 1
      .._baseEfectivo = (base['efectivo'] as num?)?.toDouble() ?? 0
      .._baseTarjeta = (base['tarjeta'] as num?)?.toDouble() ?? 0
      .._baseCuentas = base['cuentas'] ?? 0
      .._baseCancelaciones = base['cancelaciones'] ?? 0
      .._baseCancelado = (base['cancelado'] as num?)?.toDouble() ?? 0;
    if (m['inicioJornada'] != null) n.inicioJornada = DateTime.parse(m['inicioJornada']);
    n._baseRanking.addAll(Map<String, int>.from((base['ranking'] as Map?) ?? const {}));
    n._productos.addAll(lista('productos').map(Producto.fromMap));
    for (final c in lista('abiertas').map(Cuenta.fromMap)) {
      n._abiertas[c.id] = c;
    }
    n._cerradas.addAll(lista('cerradas').map(Cuenta.fromMap));
    n.cierres.addAll(lista('cierres').map(CierreDia.fromMap));
    if (m['perfil'] == 'cocina') n._colaPropia = lista('cola').map(Comanda.fromMap).toList();
    return n;
  }

  // ======================================================= datos iniciales
  void _sembrarMenu() {
    void p(String n, double pr, String c, {bool activo = true}) => _productos.add(Producto(id: _id(), nombre: n, precio: pr, categoria: c, activo: activo));
    p('Taco de pastor', 18, 'Tacos');
    p('Taco de suadero', 22, 'Tacos');
    p('Taco de bistec', 24, 'Tacos');
    p('Taco de tripa', 26, 'Tacos', activo: false);
    p('Quesadilla de queso', 38, 'Quesadillas');
    p('Quesadilla de pastor', 52, 'Quesadillas');
    p('Agua de horchata', 32, 'Bebidas');
    p('Refresco', 25, 'Bebidas');
  }

  void _sembrarDemo() {
    _sembrarMenu();
    _siguienteComanda = 45;
    _siguienteTicket = 28;
    _baseEfectivo = 3120;
    _baseTarjeta = 1740;
    _baseCuentas = 27;
    _baseCancelaciones = 3;
    _baseCancelado = 148;
    _baseRanking.addAll({'Taco de pastor': 126, 'Taco de suadero': 54, 'Agua de horchata': 38});

    final ahora = DateTime.now();
    LineaComanda l(String nombre, int cantidad, {String notas = ''}) {
      final p = _productos.firstWhere((p) => p.nombre == nombre);
      return LineaComanda(productoId: p.id, nombre: p.nombre, precio: p.precio, cantidad: cantidad, notas: notas);
    }

    void cuenta(String etiqueta, bool paraLlevar, int minutos, List<(int, EstadoComanda, int, List<LineaComanda>)> comandas) {
      final id = _id();
      _abiertas[id] = Cuenta(
        id: id,
        etiqueta: etiqueta,
        paraLlevar: paraLlevar,
        abiertaEn: ahora.subtract(Duration(minutes: minutos)),
        comandas: [
          for (final (numero, estado, hace, lineas) in comandas)
            Comanda(
              id: _id(),
              numero: numero,
              cuentaId: id,
              etiqueta: etiqueta,
              paraLlevar: paraLlevar,
              estado: estado,
              creada: ahora.subtract(Duration(minutes: hace)),
              entregadaEn: estado == EstadoComanda.entregada ? ahora.subtract(Duration(minutes: hace - 7)) : null,
              lineas: lineas,
            ),
        ],
      );
    }

    cuenta('02', false, 50, [
      (36, EstadoComanda.entregada, 45, [l('Taco de suadero', 5), l('Taco de pastor', 5), l('Taco de bistec', 2)]),
    ]);
    cuenta('04', false, 14, [
      (40, EstadoComanda.entregada, 14, [l('Taco de suadero', 2)]),
      (41, EstadoComanda.listo, 8, [l('Taco de pastor', 2)]),
      (42, EstadoComanda.preparando, 5, [l('Taco de bistec', 2)]),
      (43, EstadoComanda.pendiente, 2, [l('Taco de pastor', 4, notas: 'Pastor: sin cebolla'), l('Taco de suadero', 2), l('Agua de horchata', 2)]),
    ]);
    cuenta('05', false, 20, [
      (39, EstadoComanda.entregada, 18, [l('Taco de pastor', 4), l('Taco de bistec', 1)]),
    ]);
    cuenta('Ana', true, 1, [
      (44, EstadoComanda.pendiente, 1, [l('Taco de bistec', 3)]),
    ]);
  }
}
