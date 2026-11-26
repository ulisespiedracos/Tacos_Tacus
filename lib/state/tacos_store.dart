import 'package:flutter/foundation.dart';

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

/// Almacén en memoria con datos de demostración.
///
/// Es la fuente de datos de la interfaz mientras no se conecta Firestore. Los
/// métodos imitan las reglas del sistema (ver la red de Petri integrada):
/// solo se edita o cancela una comanda pendiente, no se cobra con comandas en
/// curso y no se cancela una cuenta con comandas en preparación.
class TacosStore extends ChangeNotifier {
  TacosStore() {
    _sembrar();
  }

  // --- configuración (administración) ---
  int numeroMesas = 6;
  String pin = '1234';
  String horaCorte = '03:00';

  // --- datos ---
  final List<Producto> _productos = [];
  final Map<String, Cuenta> _abiertas = {}; // clave: id de cuenta
  final List<Cuenta> _cerradas = [];
  int _siguienteComanda = 45;
  int _siguienteTicket = 28;
  int _siguienteId = 1;

  // Ventas previas del día (antes de esta sesión), solo para demostración.
  double _baseEfectivo = 3120;
  double _baseTarjeta = 1740;
  int _baseCuentas = 27;
  int _baseCancelaciones = 3;
  double _baseCancelado = 148;
  final Map<String, int> _baseRanking = {'Taco de pastor': 126, 'Taco de suadero': 54, 'Agua de horchata': 38};

  bool diaCerrado = false;

  /// El PIN se pidió y fue correcto en esta sesión (el acceso del dueño no es un rol).
  bool adminAbierto = false;

  void abrirAdmin() {
    adminAbierto = true;
    notifyListeners();
  }

  void cerrarAdmin() {
    adminAbierto = false;
    notifyListeners();
  }

  String _id() => 'x${_siguienteId++}';

  // ---------------------------------------------------------------- menú
  List<Producto> get productos => List.unmodifiable(_productos);
  List<Producto> get productosActivos => _productos.where((p) => p.activo).toList();
  int get ocultos => _productos.where((p) => !p.activo).length;

  List<String> get categorias {
    final vistas = <String>[];
    for (final p in _productos.where((p) => p.activo)) {
      if (!vistas.contains(p.categoria)) vistas.add(p.categoria);
    }
    return vistas;
  }

  List<String> get todasLasCategorias {
    final vistas = <String>[];
    for (final p in _productos) {
      if (!vistas.contains(p.categoria)) vistas.add(p.categoria);
    }
    return vistas;
  }

  void guardarProducto({String? id, required String nombre, required double precio, required String categoria}) {
    final i = id == null ? -1 : _productos.indexWhere((p) => p.id == id);
    if (i >= 0) {
      final p = _productos[i];
      _productos[i] = Producto(id: p.id, nombre: nombre, precio: precio, categoria: categoria, activo: p.activo);
    } else {
      _productos.add(Producto(id: _id(), nombre: nombre, precio: precio, categoria: categoria));
    }
    notifyListeners();
  }

  /// "Ocultar" desactiva el producto; no se borra para conservar el historial.
  void alternarProducto(String id) {
    final i = _productos.indexWhere((p) => p.id == id);
    final p = _productos[i];
    _productos[i] = Producto(id: p.id, nombre: p.nombre, precio: p.precio, categoria: p.categoria, activo: !p.activo);
    notifyListeners();
  }

  // ------------------------------------------------------------- cuentas
  List<Cuenta> get cuentasAbiertas => _abiertas.values.toList();

  Cuenta? cuentaPorId(String id) => _abiertas[id];

  Cuenta? cuentaDeMesa(String mesa) {
    for (final c in _abiertas.values) {
      if (!c.paraLlevar && c.etiqueta == mesa) return c;
    }
    return null;
  }

  List<Cuenta> get cuentasParaLlevar => _abiertas.values.where((c) => c.paraLlevar).toList();

  /// Devuelve la cuenta abierta de la mesa, o abre una. Una mesa solo puede
  /// tener una cuenta abierta (en Firestore lo garantiza una transacción).
  Cuenta abrirCuentaMesa(String mesa) {
    final existente = cuentaDeMesa(mesa);
    if (existente != null) return existente;
    final cuenta = Cuenta(id: _id(), etiqueta: mesa, paraLlevar: false, abiertaEn: DateTime.now());
    _abiertas[cuenta.id] = cuenta;
    notifyListeners();
    return cuenta;
  }

  Cuenta abrirCuentaParaLlevar(String nombre) {
    final cuenta = Cuenta(id: _id(), etiqueta: nombre, paraLlevar: true, abiertaEn: DateTime.now());
    _abiertas[cuenta.id] = cuenta;
    notifyListeners();
    return cuenta;
  }

  // ------------------------------------------------------------ comandas
  Comanda enviarComanda(String cuentaId, List<LineaComanda> lineas) {
    final cuenta = _abiertas[cuentaId]!;
    final comanda = Comanda(
      id: _id(),
      numero: _siguienteComanda++,
      cuentaId: cuentaId,
      etiqueta: cuenta.etiqueta,
      paraLlevar: cuenta.paraLlevar,
      estado: EstadoComanda.pendiente,
      creada: DateTime.now(),
      lineas: List.of(lineas),
    );
    _abiertas[cuentaId] = cuenta.copyWith(comandas: [...cuenta.comandas, comanda]);
    notifyListeners();
    return comanda;
  }

  /// Solo se puede editar una comanda mientras está pendiente.
  bool editarComanda(Comanda comanda, List<LineaComanda> lineas) {
    return _cambiarComanda(comanda, (c) => c.estado == EstadoComanda.pendiente ? c.copyWith(lineas: List.of(lineas)) : null);
  }

  bool cancelarComanda(Comanda comanda) {
    return _cambiarComanda(comanda, (c) => c.estado == EstadoComanda.pendiente ? c.copyWith(estado: EstadoComanda.cancelada) : null);
  }

  /// pendiente → preparando → listo (cocina) y listo → entregada (mesero).
  bool avanzar(Comanda comanda) {
    return _cambiarComanda(comanda, (c) {
      switch (c.estado) {
        case EstadoComanda.pendiente:
          return c.copyWith(estado: EstadoComanda.preparando);
        case EstadoComanda.preparando:
          return c.copyWith(estado: EstadoComanda.listo);
        case EstadoComanda.listo:
          return c.copyWith(estado: EstadoComanda.entregada, entregadaEn: DateTime.now());
        default:
          return null;
      }
    });
  }

  bool _cambiarComanda(Comanda comanda, Comanda? Function(Comanda) cambio) {
    final cuenta = _abiertas[comanda.cuentaId];
    if (cuenta == null) return false;
    final i = cuenta.comandas.indexWhere((c) => c.id == comanda.id);
    if (i < 0) return false;
    final nueva = cambio(cuenta.comandas[i]);
    if (nueva == null) return false;
    final lista = List.of(cuenta.comandas)..[i] = nueva;
    _abiertas[cuenta.id] = cuenta.copyWith(comandas: lista);
    notifyListeners();
    return true;
  }

  /// Cola de cocina: comandas en curso por orden de llegada.
  List<Comanda> get cola {
    final lista = <Comanda>[];
    for (final c in _abiertas.values) {
      lista.addAll(c.comandas.where((x) => x.enCurso));
    }
    lista.sort((a, b) => a.numero.compareTo(b.numero));
    return lista;
  }

  // --------------------------------------------------------- cobro y cierre
  /// No se cobra mientras haya comandas en curso (arco inhibidor de tc).
  bool puedeCobrar(Cuenta cuenta) => cuenta.comandas.any((c) => c.estado != EstadoComanda.cancelada) && !cuenta.hayComandasEnCurso;

  /// Cancelar la cuenta se bloquea si hay comandas en preparación (inhibidor de tx).
  bool puedeCancelarCuenta(Cuenta cuenta) => !cuenta.hayPreparando;

  Cuenta? cobrar(String cuentaId, MetodoPago metodo, double recibido) {
    final cuenta = _abiertas[cuentaId];
    if (cuenta == null || !puedeCobrar(cuenta)) return null;
    if (metodo == MetodoPago.efectivo && recibido < cuenta.total) return null;
    final pagada = cuenta.copyWith(
      estado: EstadoCuenta.pagada,
      metodo: metodo,
      recibido: metodo == MetodoPago.efectivo ? recibido : cuenta.total,
      ticket: _siguienteTicket++,
      cerradaEn: DateTime.now(),
    );
    _abiertas.remove(cuentaId);
    _cerradas.add(pagada);
    notifyListeners();
    return pagada;
  }

  /// Cancela la cuenta y sus comandas pendientes o listas (reinicio de tx).
  Cuenta? cancelarCuenta(String cuentaId, String motivo) {
    final cuenta = _abiertas[cuentaId];
    if (cuenta == null || !puedeCancelarCuenta(cuenta)) return null;
    final comandas = [
      for (final c in cuenta.comandas) c.enCurso ? c.copyWith(estado: EstadoComanda.cancelada) : c,
    ];
    final cancelada = cuenta.copyWith(
      estado: EstadoCuenta.cancelada,
      comandas: comandas,
      motivoCancelacion: motivo,
      cerradaEn: DateTime.now(),
    );
    _abiertas.remove(cuentaId);
    _cerradas.add(cancelada);
    notifyListeners();
    return cancelada;
  }

  // ------------------------------------------------------------- reportes
  ReporteDia get reporte {
    var efectivo = _baseEfectivo;
    var tarjeta = _baseTarjeta;
    var cuentas = _baseCuentas;
    var cancelaciones = _baseCancelaciones;
    var cancelado = _baseCancelado;
    final conteo = Map<String, int>.of(_baseRanking);

    for (final c in _cerradas) {
      if (c.estado == EstadoCuenta.pagada) {
        cuentas++;
        if (c.metodo == MetodoPago.efectivo) {
          efectivo += c.total;
        } else {
          tarjeta += c.total;
        }
      }
    }
    // Ranking y cancelaciones salen de todas las comandas del día.
    final todas = [..._cerradas, ..._abiertas.values];
    for (final cuenta in todas) {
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

  /// Cancelaciones registradas en esta sesión, con su motivo.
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

  /// Cierra el día: guarda el resumen y deja los contadores en cero.
  ReporteDia cerrarDia() {
    final resumen = reporte;
    _cerradas.clear();
    _baseEfectivo = 0;
    _baseTarjeta = 0;
    _baseCuentas = 0;
    _baseCancelaciones = 0;
    _baseCancelado = 0;
    _baseRanking.clear();
    diaCerrado = true;
    notifyListeners();
    return resumen;
  }

  void abrirDiaNuevo() {
    diaCerrado = false;
    notifyListeners();
  }

  // ------------------------------------------------------ administración
  void cambiarNumeroMesas(int n) {
    numeroMesas = n.clamp(1, 30);
    notifyListeners();
  }

  void cambiarHoraCorte(String valor) {
    horaCorte = valor;
    notifyListeners();
  }

  void cambiarPin(String nuevo) {
    pin = nuevo;
    notifyListeners();
  }

  // ---------------------------------------------------------- datos demo
  void _sembrar() {
    Producto p(String n, double pr, String c, {bool activo = true}) => Producto(id: _id(), nombre: n, precio: pr, categoria: c, activo: activo);
    _productos.addAll([
      p('Taco de pastor', 18, 'Tacos'),
      p('Taco de suadero', 22, 'Tacos'),
      p('Taco de bistec', 24, 'Tacos'),
      p('Taco de tripa', 26, 'Tacos', activo: false),
      p('Quesadilla de queso', 38, 'Quesadillas'),
      p('Quesadilla de pastor', 52, 'Quesadillas'),
      p('Agua de horchata', 32, 'Bebidas'),
      p('Refresco', 25, 'Bebidas'),
    ]);

    final ahora = DateTime.now();
    LineaComanda l(String n, double pr, int q, {String notas = ''}) => LineaComanda(productoId: n, nombre: n, precio: pr, cantidad: q, notas: notas);
    Comanda c(Cuenta cu, int num, EstadoComanda e, int minutos, List<LineaComanda> ls) => Comanda(
          id: _id(),
          numero: num,
          cuentaId: cu.id,
          etiqueta: cu.etiqueta,
          paraLlevar: cu.paraLlevar,
          estado: e,
          creada: ahora.subtract(Duration(minutes: minutos)),
          entregadaEn: e == EstadoComanda.entregada ? ahora.subtract(Duration(minutes: minutos - 7)) : null,
          lineas: ls,
        );

    final m2 = Cuenta(id: _id(), etiqueta: '02', paraLlevar: false, abiertaEn: ahora.subtract(const Duration(minutes: 50)));
    _abiertas[m2.id] = m2.copyWith(comandas: [
      c(m2, 36, EstadoComanda.entregada, 45, [l('Taco de suadero', 22, 5), l('Taco de pastor', 18, 5), l('Taco de bistec', 24, 2)]),
    ]);

    final m4 = Cuenta(id: _id(), etiqueta: '04', paraLlevar: false, abiertaEn: ahora.subtract(const Duration(minutes: 14)));
    _abiertas[m4.id] = m4.copyWith(comandas: [
      c(m4, 40, EstadoComanda.entregada, 14, [l('Taco de suadero', 22, 2)]),
      c(m4, 41, EstadoComanda.listo, 8, [l('Taco de pastor', 18, 2)]),
      c(m4, 42, EstadoComanda.preparando, 5, [l('Taco de bistec', 24, 2)]),
      c(m4, 43, EstadoComanda.pendiente, 2, [
        l('Taco de pastor', 18, 4, notas: 'Pastor: sin cebolla'),
        l('Taco de suadero', 22, 2),
        l('Agua de horchata', 32, 2),
      ]),
    ]);

    final m5 = Cuenta(id: _id(), etiqueta: '05', paraLlevar: false, abiertaEn: ahora.subtract(const Duration(minutes: 20)));
    _abiertas[m5.id] = m5.copyWith(comandas: [
      c(m5, 39, EstadoComanda.entregada, 18, [l('Taco de pastor', 18, 4), l('Taco de bistec', 24, 1)]),
    ]);

    final ana = Cuenta(id: _id(), etiqueta: 'Ana', paraLlevar: true, abiertaEn: ahora.subtract(const Duration(minutes: 1)));
    _abiertas[ana.id] = ana.copyWith(comandas: [
      c(ana, 44, EstadoComanda.pendiente, 1, [l('Taco de bistec', 24, 3)]),
    ]);
  }
}
