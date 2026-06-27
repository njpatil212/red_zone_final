import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/user_model.dart';
import '../services/user_service.dart';

class AuthProvider extends ChangeNotifier {
  User? _user;
  UserModel? _userModel;
  bool _isLoading = false;
  String? _errorMessage;

  // Getters
  User? get user => _user;
  UserModel? get userModel => _userModel;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  bool get isAuthenticated => _user != null;

  // Initialize auth state
  void initialize() {
    FirebaseAuth.instance.authStateChanges().listen((user) {
      _user = user;
      print('🔐 Auth state changed - User: ${user?.email}');
      
      // When user logs in, try to fetch their user data
      if (user != null) {
        _fetchUserModel(user.uid);
      } else {
        _userModel = null;
      }
      
      notifyListeners();
    });
  }

  // Fetch user model when auth state changes
  Future<void> _fetchUserModel(String uid) async {
    try {
      // Import UserService here to avoid circular dependency
      final userService = UserService();
      final userModel = await userService.getUserByUid(uid);
      print('🔐 Fetched user model in auth provider: $userModel');
      _userModel = userModel;
      
      if (userModel == null) {
        print('⚠️ User model is null, creating basic user model');
        final firebaseUser = FirebaseAuth.instance.currentUser;
        if (firebaseUser != null) {
          _userModel = UserModel.fromFirebaseUser(
            firebaseUser.uid,
            firebaseUser.displayName ?? 'User',
            firebaseUser.email ?? '',
          );
          print('📝 Created basic user model: $_userModel');
        }
      }
      
      notifyListeners();
    } catch (e) {
      print('❌ Error fetching user model in auth provider: $e');
      // Create basic user model as fallback
      final firebaseUser = FirebaseAuth.instance.currentUser;
      if (firebaseUser != null) {
        _userModel = UserModel.fromFirebaseUser(
          firebaseUser.uid,
          firebaseUser.displayName ?? 'User',
          firebaseUser.email ?? '',
        );
        print('📝 Created fallback user model: $_userModel');
        notifyListeners();
      }
    }
  }

  // Set loading state
  void setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  // Set error message
  void setError(String? error) {
    _errorMessage = error;
    notifyListeners();
  }

  // Clear error message
  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  // Update user model
  void updateUserModel(UserModel? userModel) {
    _userModel = userModel;
    notifyListeners();
  }

  // Sign out
  Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    _user = null;
    _userModel = null;
    notifyListeners();
  }
}
