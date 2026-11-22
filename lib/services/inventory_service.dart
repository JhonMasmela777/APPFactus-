import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/producto.dart';

class InventoryService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _productos =>
      _db.collection('productos');

  String _serialKey(String serial) {
    final normalizado = serial.trim().toUpperCase();
    return base64Url.encode(utf8.encode(normalizado)).replaceAll('=', '');
  }

  Stream<List<Producto>> obtenerProductos() {
    return _productos
        .orderBy('fechaRegistro', descending: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => Producto.fromMap(doc.id, doc.data()))
                  .toList(),
        );
  }

  Future<void> registrarProducto(Producto producto) async {
    final productoRef = _productos.doc();
    final serialRef = _db
        .collection('seriales')
        .doc(_serialKey(producto.serial));

    await _db.runTransaction((transaction) async {
      final serialSnapshot = await transaction.get(serialRef);

      if (serialSnapshot.exists) {
        throw Exception('El número de serie ya está registrado.');
      }

      transaction.set(productoRef, producto.toMap());

      transaction.set(serialRef, {
        'serial': producto.serial.trim().toUpperCase(),
        'productoId': productoRef.id,
        'fechaRegistro': FieldValue.serverTimestamp(),
      });
    });
  }

  // Elimina el producto y, si tiene una venta individual,
  // también elimina su venta, cuenta por cobrar y abonos.
  Future<void> eliminarProducto(Producto producto) async {
    final productoRef = _productos.doc(producto.id);

    final serialRef = _db
        .collection('seriales')
        .doc(_serialKey(producto.serial));

    // Buscar las ventas registradas.
    final ventasSnapshot = await _db.collection('ventas').get();

    final ventasRelacionadas =
        ventasSnapshot.docs.where((ventaDoc) {
          final detalle = ventaDoc.data()['productos'];

          if (detalle is! List) return false;

          return detalle.any((item) {
            if (item is! Map) return false;

            return item['productoId']?.toString() == producto.id;
          });
        }).toList();

    if (ventasRelacionadas.length > 1) {
      throw Exception(
        'Este producto aparece en varias ventas. '
        'No se realizó ninguna eliminación para proteger el historial.',
      );
    }

    DocumentReference<Map<String, dynamic>>? ventaRef;
    DocumentReference<Map<String, dynamic>>? cuentaRef;

    QuerySnapshot<Map<String, dynamic>>? abonosSnapshot;

    if (ventasRelacionadas.isNotEmpty) {
      final ventaDoc = ventasRelacionadas.first;
      final detalle = ventaDoc.data()['productos'] as List;

      // Protección: no eliminar una venta que contiene otros equipos.
      if (detalle.length != 1) {
        throw Exception(
          'Esta venta contiene varios productos. '
          'No se eliminó nada para proteger los demás equipos '
          'y sus pagos. Primero debes gestionar esa venta completa.',
        );
      }

      ventaRef = ventaDoc.reference;
      cuentaRef = _db.collection('cuentas_por_cobrar').doc(ventaDoc.id);

      // Consultar todos los abonos asociados a la cuenta.
      abonosSnapshot = await cuentaRef.collection('abonos').get();
    } else if (producto.estado == 'vendido') {
      throw Exception(
        'No se encontró la venta relacionada con este producto. '
        'No se eliminó nada para evitar dejar información incompleta.',
      );
    }

    // Verificar que el serial pertenezca al producto que vamos a borrar.
    final serialSnapshot = await serialRef.get();

    // Firestore permite un máximo de 500 operaciones por lote.
    final cantidadAbonos = abonosSnapshot?.docs.length ?? 0;

    final operaciones =
        1 + // Producto
        (serialSnapshot.data()?['productoId'] == producto.id ? 1 : 0) +
        (ventaRef != null ? 1 : 0) +
        (cuentaRef != null ? 1 : 0) +
        cantidadAbonos;

    if (operaciones > 500) {
      throw Exception(
        'Esta operación tiene demasiados registros relacionados '
        'para eliminarlos en un solo lote. No se realizó ningún cambio.',
      );
    }

    // Ejecutar las eliminaciones en un solo lote.
    final batch = _db.batch();

    batch.delete(productoRef);

    if (serialSnapshot.exists &&
        serialSnapshot.data()?['productoId'] == producto.id) {
      batch.delete(serialRef);
    }

    if (ventaRef != null) {
      batch.delete(ventaRef);
    }

    if (cuentaRef != null) {
      batch.delete(cuentaRef);
    }

    if (abonosSnapshot != null) {
      for (final abono in abonosSnapshot.docs) {
        batch.delete(abono.reference);
      }
    }

    await batch.commit();
  }

  Future<List<Producto>> obtenerDisponibles() async {
    final snapshot =
        await _productos.where('estado', isEqualTo: 'disponible').get();

    return snapshot.docs
        .map((doc) => Producto.fromMap(doc.id, doc.data()))
        .toList();
  }
}
