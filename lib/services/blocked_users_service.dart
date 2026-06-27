import 'package:cloud_firestore/cloud_firestore.dart';

class BlockedUsersService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _collection = 'blocked_users';

  // Get blocked users collection reference
  CollectionReference get _blockedUsersRef => _firestore.collection(_collection);

  // Get all blocked users
  Future<List<Map<String, dynamic>>> getBlockedUsers() async {
    try {
      print('🔒 Fetching blocked users from Firestore...');
      final snapshot = await _blockedUsersRef.get();
      print('🔒 Firestore query completed. Documents found: ${snapshot.docs.length}');
      
      final blockedUsers = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        final userData = {
          'id': doc.id,
          'userId': data['userId'] ?? '',
          'email': data['email'] ?? '',
          'name': data['name'] ?? '',
          'blockedAt': data['blockedAt'] ?? '',
        };
        print('🔒 Processed blocked user: $userData');
        return userData;
      }).toList();
      
      print('🔒 Returning ${blockedUsers.length} blocked users');
      return blockedUsers;
    } catch (e) {
      print('❌ Error in getBlockedUsers: $e');
      throw 'Failed to fetch blocked users: $e';
    }
  }

  // Block a user
  Future<String> blockUser({
    required String userId,
    required String email,
    required String name,
  }) async {
    try {
      final docRef = await _blockedUsersRef.add({
        'userId': userId,
        'email': email,
        'name': name,
        'blockedAt': FieldValue.serverTimestamp(),
      });
      return docRef.id;
    } catch (e) {
      throw 'Failed to block user: $e';
    }
  }

  // Unblock a user
  Future<void> unblockUser(String blockedUserId) async {
    try {
      await _blockedUsersRef.doc(blockedUserId).delete();
    } catch (e) {
      throw 'Failed to unblock user: $e';
    }
  }

  // Check if a user is blocked
  Future<bool> isUserBlocked(String userId) async {
    try {
      print('🔒 Checking if user $userId is in blocked_users collection...');
      final snapshot = await _blockedUsersRef
          .where('userId', isEqualTo: userId)
          .limit(1)
          .get();
      
      print('🔒 Blocked users query completed. Documents found: ${snapshot.docs.length}');
      
      final isBlocked = snapshot.docs.isNotEmpty;
      print('🔒 User $userId is blocked: $isBlocked');
      
      return isBlocked;
    } catch (e) {
      print('❌ Error in isUserBlocked: $e');
      throw 'Failed to check if user is blocked: $e';
    }
  }

  // Get blocked user by ID
  Future<Map<String, dynamic>?> getBlockedUserById(String blockedUserId) async {
    try {
      final doc = await _blockedUsersRef.doc(blockedUserId).get();
      if (doc.exists) {
        final data = doc.data() as Map<String, dynamic>;
        return {
          'id': doc.id,
          'userId': data['userId'] ?? '',
          'email': data['email'] ?? '',
          'name': data['name'] ?? '',
          'blockedAt': data['blockedAt'] ?? '',
        };
      }
      return null;
    } catch (e) {
      throw 'Failed to fetch blocked user: $e';
    }
  }
}
