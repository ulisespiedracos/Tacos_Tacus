import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/productomodel.dart';

class MenuRepository {
  MenuRepository(this._db);

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _col => _db.collection('productos');

  Stream<List<Producto>> productosActivos() {
    return _col.where('activo', isEqualTo: true).snapshots().map((snap) {
      final lista = snap.docs.map((d) => Producto.fromMap(d.id, d.data())).toList();
      lista.sort((a, b) {
        final porCategoria = a.categoria.compareTo(b.categoria);
        return porCategoria != 0 ? porCategoria : a.nombre.compareTo(b.nombre);
      });
      return lista;
    });
  }

  /// Menu de ejemplo para probar mientras no existe la pantalla de administracion.
  Future<void> sembrarMenuEjemplo() async {
    final ejemplo = <(String, double, String)>[
      ('Taco de pastor', 18, 'Tacos'),
      ('Taco de bistec', 22, 'Tacos'),
      ('Taco de suadero', 20, 'Tacos'),
      ('Gringa', 45, 'Tacos'),
      ('Refresco', 20, 'Bebidas'),
      ('Agua de horchata', 25, 'Bebidas'),
    ];
    final batch = _db.batch();
    for (final (nombre, precio, categoria) in ejemplo) {
      batch.set(_col.doc(), Producto(id: '', nombre: nombre, precio: precio, categoria: categoria).toMap());
    }
    await batch.commit();
  }
}
