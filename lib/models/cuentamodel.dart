import 'comandamodel.dart';

enum EstadoCuenta { abierta, pagada, cancelada }

enum MetodoPago { efectivo, tarjeta }

class Cuenta {
  final String id;
  // Mesa numerada ("04") o nombre del cliente si es para llevar.
  final String etiqueta;
  final bool paraLlevar;
  final DateTime abiertaEn;
  final EstadoCuenta estado;
  final List<Comanda> comandas;

  final MetodoPago? metodo;
  final double? recibido;
  final int? ticket;
  final String? motivoCancelacion;
  final DateTime? cerradaEn;

  Cuenta({
    required this.id,
    required this.etiqueta,
    required this.paraLlevar,
    required this.abiertaEn,
    this.estado = EstadoCuenta.abierta,
    this.comandas = const [],
    this.metodo,
    this.recibido,
    this.ticket,
    this.motivoCancelacion,
    this.cerradaEn,
  });

  /// Las comandas canceladas no suman a la cuenta.
  double get total => comandas.where((c) => c.estado != EstadoComanda.cancelada).fold(0, (s, c) => s + c.total);

  int get productos => comandas.where((c) => c.estado != EstadoComanda.cancelada).fold(0, (s, c) => s + c.productos);

  bool get hayComandasEnCurso => comandas.any((c) => c.enCurso);

  bool get hayPreparando => comandas.any((c) => c.estado == EstadoComanda.preparando);

  double get cambio => (recibido ?? 0) - total;

  String get titulo => paraLlevar ? 'Para llevar · $etiqueta' : 'Mesa $etiqueta';

  Cuenta copyWith({
    EstadoCuenta? estado,
    List<Comanda>? comandas,
    MetodoPago? metodo,
    double? recibido,
    int? ticket,
    String? motivoCancelacion,
    DateTime? cerradaEn,
  }) =>
      Cuenta(
        id: id,
        etiqueta: etiqueta,
        paraLlevar: paraLlevar,
        abiertaEn: abiertaEn,
        estado: estado ?? this.estado,
        comandas: comandas ?? this.comandas,
        metodo: metodo ?? this.metodo,
        recibido: recibido ?? this.recibido,
        ticket: ticket ?? this.ticket,
        motivoCancelacion: motivoCancelacion ?? this.motivoCancelacion,
        cerradaEn: cerradaEn ?? this.cerradaEn,
      );
}
