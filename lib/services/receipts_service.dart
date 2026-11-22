import 'package:cloud_firestore/cloud_firestore.dart';

class ReceiptsService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  Stream<QuerySnapshot<Map<String, dynamic>>> obtenerComprobantes() {
    return _db
        .collection('ventas')
        .orderBy('fecha', descending: true)
        .snapshots();
  }
}
