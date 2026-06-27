import 'package:flutter/foundation.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/contact_model.dart';
import '../services/contact_service.dart';

class ContactProvider extends ChangeNotifier {
  final ContactService _contactService = ContactService();

  // State variables
  List<ContactModel> _emergencyContacts = [];
  List<ContactModel> _personalContacts = [];
  bool _isLoading = false;
  String? _error;

  // Getters
  List<ContactModel> get emergencyContacts => _emergencyContacts;
  List<ContactModel> get personalContacts => _personalContacts;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // Get all contacts (emergency + personal)
  List<ContactModel> get allContacts => [..._emergencyContacts, ..._personalContacts];

  // Initialize contacts
  Future<void> initializeContacts() async {
    setLoading(true);
    clearError();

    try {
      await Future.wait([
        fetchEmergencyContacts(),
        fetchPersonalContacts(),
      ]);
    } catch (e) {
      setError(e.toString());
    } finally {
      setLoading(false);
    }
  }

  // Fetch emergency contacts
  Future<void> fetchEmergencyContacts() async {
    try {
      _emergencyContacts = await _contactService.getEmergencyContacts();
      notifyListeners();
    } catch (e) {
      setError(e.toString());
    }
  }

  // Fetch personal contacts
  Future<void> fetchPersonalContacts() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }
      _personalContacts = await _contactService.getPersonalContacts(user.uid);
      notifyListeners();
    } catch (e) {
      setError(e.toString());
    }
  }

  // Add emergency contact
  Future<bool> addEmergencyContact(ContactModel contact) async {
    setLoading(true);
    clearError();

    try {
      final contactId = await _contactService.addEmergencyContact(contact);
      final newContact = contact.copyWith(id: contactId);
      _emergencyContacts.add(newContact);
      notifyListeners();
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Add personal contact
  Future<bool> addPersonalContact(ContactModel contact) async {
    setLoading(true);
    clearError();

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }
      final contactId = await _contactService.addPersonalContact(contact, user.uid);
      final newContact = contact.copyWith(id: contactId);
      _personalContacts.add(newContact);
      notifyListeners();
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Update emergency contact
  Future<bool> updateEmergencyContact(ContactModel contact) async {
    setLoading(true);
    clearError();

    try {
      await _contactService.updateEmergencyContact(contact);
      final index = _emergencyContacts.indexWhere((c) => c.id == contact.id);
      if (index != -1) {
        _emergencyContacts[index] = contact;
        notifyListeners();
      }
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Update personal contact
  Future<bool> updatePersonalContact(ContactModel contact) async {
    setLoading(true);
    clearError();

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }
      await _contactService.updatePersonalContact(contact, user.uid);
      final index = _personalContacts.indexWhere((c) => c.id == contact.id);
      if (index != -1) {
        _personalContacts[index] = contact;
        notifyListeners();
      }
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Delete emergency contact
  Future<bool> deleteEmergencyContact(String contactId) async {
    setLoading(true);
    clearError();

    try {
      await _contactService.deleteEmergencyContact(contactId);
      _emergencyContacts.removeWhere((c) => c.id == contactId);
      notifyListeners();
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Delete personal contact
  Future<bool> deletePersonalContact(String contactId) async {
    setLoading(true);
    clearError();

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }
      await _contactService.deletePersonalContact(contactId, user.uid);
      _personalContacts.removeWhere((c) => c.id == contactId);
      notifyListeners();
      return true;
    } catch (e) {
      setError(e.toString());
      return false;
    } finally {
      setLoading(false);
    }
  }

  // Search contacts
  List<ContactModel> searchContacts(String query) {
    if (query.isEmpty) return allContacts;

    final lowerQuery = query.toLowerCase();
    return allContacts.where((contact) {
      return contact.name.toLowerCase().contains(lowerQuery) ||
             (contact.service?.toLowerCase().contains(lowerQuery) ?? false) ||
             (contact.relation?.toLowerCase().contains(lowerQuery) ?? false) ||
             contact.phone.contains(query);
    }).toList();
  }

  // Get emergency contacts for quick call
  List<ContactModel> get quickEmergencyContacts {
    return _emergencyContacts.take(3).toList(); // Show top 3 for quick call
  }

  // Get contact by ID
  ContactModel? getContactById(String contactId) {
    try {
      return allContacts.firstWhere((contact) => contact.id == contactId);
    } catch (e) {
      return null;
    }
  }

  // Refresh all contacts
  Future<void> refreshContacts() async {
    await initializeContacts();
  }

  // Refresh emergency contacts only
  Future<void> refreshEmergencyContacts() async {
    await fetchEmergencyContacts();
  }

  // Refresh personal contacts only
  Future<void> refreshPersonalContacts() async {
    await fetchPersonalContacts();
  }

  // State management helpers
  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void setError(String error) {
    _error = error;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // Get contact statistics
  Map<String, int> get contactStats {
    return {
      'totalEmergency': _emergencyContacts.length,
      'totalPersonal': _personalContacts.length,
      'total': allContacts.length,
    };
  }

  // Get contacts by service type (for emergency contacts)
  List<ContactModel> getEmergencyContactsByService(String service) {
    return _emergencyContacts
        .where((contact) => contact.service == service)
        .toList();
  }

  // Get contacts by relation (for personal contacts)
  List<ContactModel> getPersonalContactsByRelation(String relation) {
    return _personalContacts
        .where((contact) => contact.relation == relation)
        .toList();
  }

  // Clear all contacts (for testing or logout)
  void clearAllContacts() {
    _emergencyContacts.clear();
    _personalContacts.clear();
    notifyListeners();
  }
}
