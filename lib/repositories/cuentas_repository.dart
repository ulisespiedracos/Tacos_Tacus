import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/comandamodel.dart';

class CuentasRepository {
  CuentasRepository(this._db);

  final FirebaseFirestore _db;

  /// Estados que la cocina todavia debe atender.
  static const _activos = ['pendiente', 'preparando', 'listo'];

  /// Abre la cuenta de la mesa, o devuelve la que ya esta abierta.
  /// Una mesa tiene como maximo una cuenta abierta: el documento
  /// `mesas/{numero}` apunta a ella y se actualiza dentro de una transaccion.
  Future<String> abrirCuentaMesa(String mesa) {
    final mesaRef = _db.collection('mesas').doc(mesa);
    return _db.runTransaction((tx) async {
      final mesaSnap = await tx.get(mesaRef);
      final existente = mesaSnap.data()?['cuentaId'] as String?;
      if (existente != null) return existente;

      final cuentaRef = _db.collection('cuentas').doc();
      tx.set(cuentaRef, {
        'mesa': mesa,
        'paraLlevar': false,
        'estado': 'abierta',
        'creada': FieldValue.serverTimestamp(),
      });
      tx.set(mesaRef, {'cuentaId': cuentaRef.id});
      return cuentaRef.id;
    });
  }

  /// Las cuentas para llevar se identifican por el nombre del cliente.
  Future<String> abrirCuentaParaLlevar(String nombre) async {
    final ref = await _db.collection('cuentas').add({
      'mesa': nombre,
      'paraLlevar': true,
      'estado': 'abierta',
      'creada': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> enviarComanda({
    required String cuentaId,
    required String etiqueta,
    required bool paraLlevar,
    required List<LineaComanda> lineas,
  }) {
    final comanda = Comanda(
      id: '',
      cuentaId: cuentaId,
      etiqueta: etiqueta,
      paraLlevar: paraLlevar,
      estado: EstadoComanda.pendiente,
      creada: null,
      lineas: lineas,
    );
    return _db.collection('comandas').add(comanda.toMap());
  }

  /// Cola de la cocina, por orden de llegada.
  Stream<List<Comanda>> colaCocina() {
    return _db
        .collection('comandas')
        .where('estado', whereIn: _activos)
        .snapshots()
        .map((snap) {
      final lista = snap.docs.map((d) => Comanda.fromMap(d.id, d.data())).toList();
      // Orden en el cliente para no requerir un indice compuesto.
      // Las comandas recien creadas (creada == null) van al final.
      lista.sort((a, b) {
        final fa = a.creada, fb = b.creada;
        if (fa == null && fb == null) return 0;
        if (fa == null) return 1;
        if (fb == null) return -1;
        return fa.compareTo(fb);
      });
      return lista;
    });
  }
}
