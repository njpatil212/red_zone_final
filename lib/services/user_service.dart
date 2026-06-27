import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/user_model.dart';

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String collection = 'users';

  // Create or update user in Firestore
  Future<void> saveUser(UserModel user) async {
    try {
      // uid is now non-nullable, no need for null check
      print('Saving user with UID: ${user.uid}'); // Debug log
      print('User data: ${user.toMap()}'); // Debug log
      
      await _firestore.collection(collection).doc(user.uid).set(user.toMap());
      print('User saved successfully'); // Debug log
    } catch (e) {
      print('Firestore save error: $e'); // Debug log
      print('Error type: ${e.runtimeType}'); // Debug log
      // Re-throw the original exception instead of converting to string
      rethrow;
    }
  }

  // Get user by UID
  Future<UserModel?> getUserByUid(String uid) async {
    try {
      DocumentSnapshot doc = await _firestore.collection(collection).doc(uid).get();
      
      if (doc.exists) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }
      return null;
    } catch (e) {
      throw 'Error fetching user data: ${e.toString()}';
    }
  }

  // Get user by email
  Future<UserModel?> getUserByEmail(String email) async {
    try {
      QuerySnapshot querySnapshot = await _firestore
          .collection(collection)
          .where('email', isEqualTo: email)
          .limit(1)
          .get();
      
      if (querySnapshot.docs.isNotEmpty) {
        DocumentSnapshot doc = querySnapshot.docs.first;
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }
      return null;
    } catch (e) {
      throw 'Error fetching user by email: ${e.toString()}';
    }
  }

  // Update user data
  Future<void> updateUser(String uid, Map<String, dynamic> data) async {
    try {
      await _firestore.collection(collection).doc(uid).update(data);
    } catch (e) {
      throw 'Error updating user data: ${e.toString()}';
    }
  }

  // Update last login time
 Future<void> updateLastLogin(String uid) async {
  try {
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set({
          'lastLogin': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  } catch (e) {
    print("Error updating last login: $e");
  }
}

  // Delete user
  Future<void> deleteUser(String uid) async {
    try {
      await _firestore.collection(collection).doc(uid).delete();
    } catch (e) {
      throw 'Error deleting user: ${e.toString()}';
    }
  }

  // Check if user exists
  Future<bool> userExists(String uid) async {
    try {
      DocumentSnapshot doc = await _firestore.collection(collection).doc(uid).get();
      return doc.exists;
    } catch (e) {
      throw 'Error checking user existence: ${e.toString()}';
    }
  }

  // Get all users (for admin purposes)
  Future<List<UserModel>> getAllUsers() async {
    try {
      QuerySnapshot querySnapshot = await _firestore.collection(collection).get();
      
      return querySnapshot.docs.map((doc) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }).toList();
    } catch (e) {
      throw 'Error fetching all users: ${e.toString()}';
    }
  }

  // Search users by name
  Future<List<UserModel>> searchUsersByName(String name) async {
    try {
      QuerySnapshot querySnapshot = await _firestore
          .collection(collection)
          .where('name', isGreaterThanOrEqualTo: name)
          .where('name', isLessThanOrEqualTo: name + '\uf8ff')
          .get();
      
      return querySnapshot.docs.map((doc) {
        return UserModel.fromMap(doc.data() as Map<String, dynamic>, doc.id);
      }).toList();
    } catch (e) {
      throw 'Error searching users: ${e.toString()}';
    }
  }
}
