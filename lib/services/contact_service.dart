import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/contact_model.dart';

class ContactService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Get emergency contacts collection reference
  CollectionReference get _emergencyContactsRef =>
      _firestore.collection('emergency_contacts');

  // Get personal contacts collection reference for a specific user
  CollectionReference _getPersonalContactsRef(String userId) =>
      _firestore.collection('users').doc(userId).collection('personal_contacts');

  // Fetch all emergency contacts
  Future<List<ContactModel>> getEmergencyContacts() async {
    try {
      final snapshot = await _emergencyContactsRef.get();
      return snapshot.docs.map((doc) {
        return ContactModel.fromEmergencyDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }).toList();
    } catch (e) {
      throw 'Failed to fetch emergency contacts: $e';
    }
  }

  // Fetch personal contacts for a specific user
  Future<List<ContactModel>> getPersonalContacts(String userId) async {
    try {
      final snapshot = await _getPersonalContactsRef(userId).get();
      return snapshot.docs.map((doc) {
        return ContactModel.fromPersonalDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }).toList();
    } catch (e) {
      throw 'Failed to fetch personal contacts: $e';
    }
  }

  // Add emergency contact
  Future<String> addEmergencyContact(ContactModel contact) async {
    try {
      final docRef = await _emergencyContactsRef.add(contact.toEmergencyDoc());
      return docRef.id;
    } catch (e) {
      throw 'Failed to add emergency contact: $e';
    }
  }

  // Add personal contact for a specific user
  Future<String> addPersonalContact(ContactModel contact, String userId) async {
    try {
      final docRef = await _getPersonalContactsRef(userId).add(contact.toPersonalDoc());
      return docRef.id;
    } catch (e) {
      throw 'Failed to add personal contact: $e';
    }
  }

  // Update emergency contact
  Future<void> updateEmergencyContact(ContactModel contact) async {
    try {
      if (contact.id == null) {
        throw 'Contact ID is required for update';
      }
      await _emergencyContactsRef
          .doc(contact.id)
          .update(contact.toEmergencyDoc());
    } catch (e) {
      throw 'Failed to update emergency contact: $e';
    }
  }

  // Update personal contact for a specific user
  Future<void> updatePersonalContact(ContactModel contact, String userId) async {
    try {
      if (contact.id == null) {
        throw 'Contact ID is required for update';
      }
      await _getPersonalContactsRef(userId)
          .doc(contact.id)
          .update(contact.toPersonalDoc());
    } catch (e) {
      throw 'Failed to update personal contact: $e';
    }
  }

  // Delete emergency contact
  Future<void> deleteEmergencyContact(String contactId) async {
    try {
      await _emergencyContactsRef.doc(contactId).delete();
    } catch (e) {
      throw 'Failed to delete emergency contact: $e';
    }
  }

  // Delete personal contact for a specific user
  Future<void> deletePersonalContact(String contactId, String userId) async {
    try {
      await _getPersonalContactsRef(userId).doc(contactId).delete();
    } catch (e) {
      throw 'Failed to delete personal contact: $e';
    }
  }

  // Get single emergency contact by ID
  Future<ContactModel?> getEmergencyContactById(String contactId) async {
    try {
      final doc = await _emergencyContactsRef.doc(contactId).get();
      if (doc.exists) {
        return ContactModel.fromEmergencyDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }
      return null;
    } catch (e) {
      throw 'Failed to fetch emergency contact: $e';
    }
  }

  // Get single personal contact by ID for a specific user
  Future<ContactModel?> getPersonalContactById(String contactId, String userId) async {
    try {
      final doc = await _getPersonalContactsRef(userId).doc(contactId).get();
      if (doc.exists) {
        return ContactModel.fromPersonalDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }
      return null;
    } catch (e) {
      throw 'Failed to fetch personal contact: $e';
    }
  }

  // Search emergency contacts by name or service
  Future<List<ContactModel>> searchEmergencyContacts(String query) async {
    try {
      final snapshot = await _emergencyContactsRef
          .where('name', isGreaterThanOrEqualTo: query)
          .where('name', isLessThanOrEqualTo: query + '\uf8ff')
          .get();
      
      return snapshot.docs.map((doc) {
        return ContactModel.fromEmergencyDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }).toList();
    } catch (e) {
      throw 'Failed to search emergency contacts: $e';
    }
  }

  // Search personal contacts by name or relation for a specific user
  Future<List<ContactModel>> searchPersonalContacts(String query, String userId) async {
    try {
      final snapshot = await _getPersonalContactsRef(userId)
          .where('name', isGreaterThanOrEqualTo: query)
          .where('name', isLessThanOrEqualTo: query + '\uf8ff')
          .get();
      
      return snapshot.docs.map((doc) {
        return ContactModel.fromPersonalDoc(
          doc.data() as Map<String, dynamic>,
          doc.id,
        );
      }).toList();
    } catch (e) {
      throw 'Failed to search personal contacts: $e';
    }
  }
}
