import 'package:cloud_firestore/cloud_firestore.dart';

class ReportsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerProductos() {
    return _db.collection('productos').snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerVentas() {
    return _db
        .collection('ventas')
        .orderBy('fecha', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerCuentas() {
    return _db.collection('cuentas_por_cobrar').snapshots();
  }
}
