import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../screens/login_screen.dart';
import '../screens/home_screen.dart';
import '../services/blocked_users_service.dart';

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final BlockedUsersService _blockedUsersService = BlockedUsersService();
  bool _isCheckingBlocked = false;
  bool _shouldShowBlockedError = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        
        if (snapshot.hasData) {
          // User is authenticated, check if blocked before navigating
          return FutureBuilder<bool>(
            future: _checkIfBlocked(snapshot.data!.uid),
            builder: (context, blockedSnapshot) {
              if (blockedSnapshot.connectionState == ConnectionState.waiting) {
                return const Scaffold(
                  body: Center(child: CircularProgressIndicator()),
                );
              }
              
              // Always return HomeScreen here - if user is blocked, they'll be signed out and handled below
              return const HomeScreen();
            },
          );
        } else {
          // User is not authenticated
          print('📱 AuthWrapper: User not authenticated, shouldShowBlockedError: $_shouldShowBlockedError');
          final loginScreen = LoginScreen(showBlockedError: _shouldShowBlockedError);
          _shouldShowBlockedError = false; // Reset after using
          return loginScreen;
        }
      },
    );
  }

  Future<bool> _checkIfBlocked(String uid) async {
    if (_isCheckingBlocked) return false;
    _isCheckingBlocked = true;
    
    try {
      print('🔒 AuthWrapper: Checking if user $uid is blocked...');
      final isBlocked = await _blockedUsersService.isUserBlocked(uid);
      print('🔒 AuthWrapper: User $uid blocked status: $isBlocked');
      
      if (isBlocked) {
        // Set the flag BEFORE signing out so it persists through the auth state change
        _shouldShowBlockedError = true;
        print('📱 AuthWrapper: Setting blocked error flag to true');
        
        // Sign out the blocked user
        await FirebaseAuth.instance.signOut();
        print('🔐 AuthWrapper: Signed out blocked user');
      }
      
      return isBlocked;
    } catch (e) {
      print('❌ AuthWrapper: Error checking blocked status: $e');
      return false;
    } finally {
      _isCheckingBlocked = false;
    }
  }
}
