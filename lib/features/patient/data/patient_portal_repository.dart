import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../domain/patient_models.dart';

/// Read adapter based on the existing Eva/staff/admin field names. Never
/// guesses write permissions or submits patient data against an unverified API.
class PatientPortalRepository {
  const PatientPortalRepository(this.uid);
  final String uid;
  FirebaseFirestore get _db {
    if (Firebase.apps.isEmpty || FirebaseAuth.instance.currentUser?.uid != uid) {
      throw StateError('Sesi Firebase tidak tersedia. Masuk kembali.');
    }
    return FirebaseFirestore.instance;
  }
  Stream<List<PatientPackage>> packages(String category) async* {
    yield* _db.collection('service_packages').where('category_id', isEqualTo: category).where('is_active', isEqualTo: true)
      .snapshots().map((snap) => snap.docs.where((doc) => doc.data()['is_active'] == true).map((doc) {
        final d = doc.data();
        final needs = d['requires_prescription'] == true;
        return PatientPackage(doc.id, category, '${d['name'] ?? 'Paket layanan'}',
          '${d['description'] ?? ''}', category == 'fisioterapi' ? 'Surat rujukan/pengantar' :
          category == 'lab' ? 'Formulir permintaan lab/pengantar dokter' : needs ? 'Resep dokter' : '',
          category == 'farmasi' ? null : (d['base_price'] as num?)?.toInt(), simrsCode: '${d['simrs_service_code'] ?? ''}');
      }).toList());
  }
  Stream<List<Map<String, dynamic>>> patientDocuments(String collection) async* {
    if (collection != 'bookings' && collection != 'medical_records') {
      throw ArgumentError('Koleksi tidak didukung');
    }
    yield* _db.collection(collection).where('patient_uid', isEqualTo: uid).snapshots().map((snap) {
      final rows = snap.docs.map((doc) => <String,dynamic>{...doc.data(), '_id': doc.id}).toList();
      int time(Map<String,dynamic> row) => (row['created_at'] is Timestamp) ? (row['created_at'] as Timestamp).millisecondsSinceEpoch : 0;
      rows.sort((a,b) => time(b).compareTo(time(a)));
      return rows;
    });
  }
  Stream<Map<String,dynamic>?> booking(String id) async* {
    yield* _db.collection('bookings').doc(id).snapshots().map((doc) {
      final data = doc.data();
      return data == null || data['patient_uid'] != uid ? null : data;
    });
  }
  Stream<Map<String,dynamic>?> profile() async* {
    yield* _db.collection('users').doc(uid).snapshots().map((doc) => doc.data());
  }
}
