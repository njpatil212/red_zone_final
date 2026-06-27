import 'package:cloud_firestore/cloud_firestore.dart';

class EmergencyContactService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<QuerySnapshot> getEmergencyContacts() {
    return _firestore
        .collection('emergency_contacts')
        .orderBy('name')
        .snapshots();
  }

  Future<List<Map<String, dynamic>>> getEmergencyContactsList() async {
    try {
      final snapshot = await _firestore
          .collection('emergency_contacts')
          .orderBy('name')
          .get();
      
      return snapshot.docs.map((doc) {
        final data = doc.data();
        data['id'] = doc.id;
        return data;
      }).toList();
    } catch (e) {
      throw Exception('Failed to fetch emergency contacts: $e');
    }
  }
}
