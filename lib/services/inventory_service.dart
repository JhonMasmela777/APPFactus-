import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/producto.dart';

class InventoryService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _productos =>
      _db.collection('productos');

  CollectionReference<Map<String, dynamic>> get _seriales =>
      _db.collection('seriales');

  CollectionReference<Map<String, dynamic>> get _ventas =>
      _db.collection('ventas');

  CollectionReference<Map<String, dynamic>> get _cuentas =>
      _db.collection('cuentas_por_cobrar');

  String _serialKey(String serial) {
    final normalizado = serial.trim().toUpperCase();

    return base64Url.encode(utf8.encode(normalizado)).replaceAll('=', '');
  }

  List<String> _obtenerSeriales(Producto producto) {
    final seriales =
        producto.seriales
            .map((serial) => serial.trim().toUpperCase())
            .where((serial) => serial.isNotEmpty)
            .toList();

    if (seriales.isEmpty && producto.serial.trim().isNotEmpty) {
      seriales.add(producto.serial.trim().toUpperCase());
    }

    return seriales;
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
    if (producto.categoria.trim().isEmpty) {
      throw Exception('Debes seleccionar una categoría.');
    }

    if (producto.cantidad <= 0) {
      throw Exception('La cantidad debe ser mayor que cero.');
    }

    final productoRef = _productos.doc();
    final serialesProducto = _obtenerSeriales(producto);

    if (producto.categoria.trim().toLowerCase() == 'memorias ram' &&
        serialesProducto.isNotEmpty) {
      throw Exception(
        'Las memorias RAM se registran por cantidad y no necesitan seriales.',
      );
    }

    if (serialesProducto.toSet().length != serialesProducto.length) {
      throw Exception('Hay números de serie repetidos en el registro.');
    }

    if (serialesProducto.isNotEmpty &&
        serialesProducto.length != producto.cantidad) {
      throw Exception(
        'La cantidad registrada debe coincidir con el número de seriales. '
        'Un serial por cada unidad.',
      );
    }

    final serialRefs =
        serialesProducto
            .map((serial) => _seriales.doc(_serialKey(serial)))
            .toList();

    await _db.runTransaction((transaction) async {
      final snapshots = <DocumentSnapshot<Map<String, dynamic>>>[];

      for (final serialRef in serialRefs) {
        snapshots.add(await transaction.get(serialRef));
      }

      for (final snapshot in snapshots) {
        if (snapshot.exists) {
          throw Exception('Uno de los números de serie ya está registrado.');
        }
      }

      transaction.set(productoRef, {
        ...producto.toMap(),
        'serial': serialesProducto.isNotEmpty ? serialesProducto.first : '',
        'seriales': serialesProducto,
        'cantidad': producto.cantidad,
        'estado': producto.cantidad > 0 ? 'disponible' : 'agotado',
      });

      for (int i = 0; i < serialRefs.length; i++) {
        transaction.set(serialRefs[i], {
          'serial': serialesProducto[i],
          'productoId': productoRef.id,
          'estado': 'disponible',
          'fechaRegistro': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  // =====================================================
  // ELIMINACIÓN COMPLETA DEL PRODUCTO Y SUS REGISTROS
  // =====================================================

  Future<void> eliminarProducto(Producto producto) async {
    final productoRef = _productos.doc(producto.id);

    // 1. Buscar todas las ventas que contienen el producto.
    final ventasSnapshot = await _ventas.get();

    final ventasRelacionadas =
        ventasSnapshot.docs.where((ventaDoc) {
          final detalle = ventaDoc.data()['productos'];

          if (detalle is! List) return false;

          return detalle.any((item) {
            if (item is! Map) return false;

            return item['productoId']?.toString() == producto.id;
          });
        }).toList();

    // 2. Procesar cada venta relacionada.
    for (final ventaDoc in ventasRelacionadas) {
      final ventaId = ventaDoc.id;
      final venta = ventaDoc.data();

      final detalleOriginal = venta['productos'];

      if (detalleOriginal is! List) continue;

      final productosRestantes =
          detalleOriginal
              .where((item) {
                if (item is! Map) return true;

                return item['productoId']?.toString() != producto.id;
              })
              .map((item) {
                return Map<String, dynamic>.from(item as Map);
              })
              .toList();

      // Buscar la cuenta por cobrar asociada a la venta.
      final cuentasRelacionadas = <DocumentReference<Map<String, dynamic>>>[];

      final cuentaDirecta = _cuentas.doc(ventaId);
      final cuentaDirectaSnapshot = await cuentaDirecta.get();

      if (cuentaDirectaSnapshot.exists) {
        cuentasRelacionadas.add(cuentaDirecta);
      }

      final cuentasPorVenta =
          await _cuentas.where('ventaId', isEqualTo: ventaId).get();

      for (final cuentaDoc in cuentasPorVenta.docs) {
        if (!cuentasRelacionadas.any((ref) => ref.id == cuentaDoc.id)) {
          cuentasRelacionadas.add(cuentaDoc.reference);
        }
      }

      // CASO A: la venta no tiene otros productos.
      // Eliminar venta, cuentas y subcolecciones de abonos.
      if (productosRestantes.isEmpty) {
        for (final cuentaRef in cuentasRelacionadas) {
          final abonosSnapshot = await cuentaRef.collection('abonos').get();

          await _eliminarReferenciasEnLotes(
            abonosSnapshot.docs.map((doc) => doc.reference).toList(),
          );
        }

        final batch = _db.batch();

        batch.delete(ventaDoc.reference);

        for (final cuentaRef in cuentasRelacionadas) {
          batch.delete(cuentaRef);
        }

        await batch.commit();

        continue;
      }

      // CASO B: la venta contiene otros productos.
      // Recalcular el total sin eliminar los demás productos.
      double nuevoTotal = 0;

      for (final item in productosRestantes) {
        final cantidad = (item['cantidad'] as num?)?.toDouble() ?? 1;

        final precioUnitario =
            (item['precioUnitario'] as num?)?.toDouble() ??
            (item['precio'] as num?)?.toDouble() ??
            0;

        final subtotal =
            (item['subtotal'] as num?)?.toDouble() ?? cantidad * precioUnitario;

        nuevoTotal += subtotal;
      }

      final totalAbonado = (venta['totalAbonado'] as num?)?.toDouble() ?? 0;

      final nuevoSaldo =
          (nuevoTotal - totalAbonado).clamp(0.0, double.infinity).toDouble();

      final saldoFavor =
          (totalAbonado - nuevoTotal).clamp(0.0, double.infinity).toDouble();

      final batch = _db.batch();

      batch.update(ventaDoc.reference, {
        'productos': productosRestantes,
        'total': nuevoTotal,
        'saldoPendiente': nuevoSaldo,
        'saldoFavor': saldoFavor,
      });

      // Actualizar las cuentas por cobrar relacionadas.
      for (final cuentaRef in cuentasRelacionadas) {
        final cuentaSnapshot = await cuentaRef.get();

        if (!cuentaSnapshot.exists) continue;

        batch.update(cuentaRef, {
          'totalVenta': nuevoTotal,
          'saldoPendiente': nuevoSaldo,
          'totalAbonado': totalAbonado,
          'saldoFavor': saldoFavor,
          'estado': nuevoSaldo <= 0 ? 'pagada' : 'pendiente',
        });
      }

      await batch.commit();
    }

    // 3. Buscar todos los seriales relacionados con el producto.
    final serialesSnapshot =
        await _seriales.where('productoId', isEqualTo: producto.id).get();

    final referenciasSeriales = <DocumentReference<Map<String, dynamic>>>[];

    for (final documento in serialesSnapshot.docs) {
      referenciasSeriales.add(documento.reference);
    }

    // Revisar también los seriales guardados en el producto.
    final serialesProducto = _obtenerSeriales(producto);

    for (final serial in serialesProducto) {
      final referencia = _seriales.doc(_serialKey(serial));

      final yaEncontrado = referenciasSeriales.any(
        (ref) => ref.id == referencia.id,
      );

      if (yaEncontrado) continue;

      final documento = await referencia.get();

      if (documento.exists && documento.data()?['productoId'] == producto.id) {
        referenciasSeriales.add(referencia);
      }
    }

    // 4. Eliminar seriales en grupos.
    await _eliminarReferenciasEnLotes(referenciasSeriales);

    // 5. Eliminar el producto del inventario.
    await productoRef.delete();
  }

  // Elimina documentos respetando el límite de operaciones por lote.
  Future<void> _eliminarReferenciasEnLotes(
    List<DocumentReference<Map<String, dynamic>>> referencias,
  ) async {
    const limiteLote = 450;

    for (int inicio = 0; inicio < referencias.length; inicio += limiteLote) {
      final fin = (inicio + limiteLote).clamp(0, referencias.length);

      final batch = _db.batch();

      for (final referencia in referencias.sublist(inicio, fin)) {
        batch.delete(referencia);
      }

      await batch.commit();
    }
  }

  Future<List<Producto>> obtenerDisponibles() async {
    final snapshot = await _productos.get();

    return snapshot.docs
        .map((doc) => Producto.fromMap(doc.id, doc.data()))
        .where(
          (producto) =>
              producto.estado == 'disponible' && producto.cantidad > 0,
        )
        .toList();
  }
}
