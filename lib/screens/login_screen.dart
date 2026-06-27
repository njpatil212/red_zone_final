import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'register_screen.dart';
import 'home_screen.dart';
import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../models/user_model.dart';
import '../providers/auth_provider.dart' as auth;
import '../widgets/custom_snackbar.dart';

class LoginScreen extends StatefulWidget {
  final bool showBlockedError;
  
  const LoginScreen({super.key, this.showBlockedError = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPasswordVisible = false;
  bool _rememberMe = false;
  final AuthService _authService = AuthService();
  final UserService _userService = UserService();

  @override
  void initState() {
    super.initState();
    print('📱 LoginScreen: initState called, showBlockedError: ${widget.showBlockedError}');
    // Show blocked error message if this screen was opened due to blocked user
    if (widget.showBlockedError) {
      print('📱 LoginScreen: Scheduling blocked error display');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        print('📱 LoginScreen: PostFrameCallback triggered');
        _showBlockedUserError();
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _showBlockedUserError() {
    print('📱 LoginScreen: _showBlockedUserError called, mounted: $mounted');
    if (mounted) {
      print('📱 LoginScreen: Showing blocked user error');
      
      // Try a simpler snackbar first
      try {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Your account has been blocked. Please contact support.',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            backgroundColor: Colors.red,
            duration: Duration(seconds: 8),
            behavior: SnackBarBehavior.floating,
          ),
        );
        print('📱 LoginScreen: Snackbar shown successfully');
      } catch (e) {
        print('❌ LoginScreen: Error showing snackbar: $e');
      }
      
      // Show dialog after a short delay
      Future.delayed(const Duration(milliseconds: 1000), () {
        if (mounted) {
          print('📱 LoginScreen: Showing dialog');
          showDialog(
            context: context,
            barrierDismissible: false,
            builder: (context) => AlertDialog(
              title: Row(
                children: [
                  Icon(Icons.block, color: Colors.red, size: 24),
                  const SizedBox(width: 10),
                  const Text('Access Denied'),
                ],
              ),
              content: const Text(
                'Your account has been blocked. Please contact support for assistance.',
                style: TextStyle(fontSize: 16),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        } else {
          print('❌ LoginScreen: Widget not mounted for dialog');
        }
      });
    } else {
      print('❌ LoginScreen: Widget not mounted');
    }
  }

  // Firebase login function
  void _handleLogin() async {
    if (!mounted) return;
    
    if (_formKey.currentState!.validate()) {
      final authProvider = Provider.of<auth.AuthProvider>(context, listen: false);
      authProvider.setLoading(true);
      authProvider.clearError();

      try {
        // Sign in with Firebase
        UserCredential? userCredential = await _authService.signInWithEmailAndPassword(
          _emailController.text.trim(),
          _passwordController.text,
        );

        if (userCredential != null) {
          // Check if user is still authenticated (AuthWrapper might have signed out blocked users)
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser == null) {
            // User was signed out by AuthWrapper (likely blocked), don't proceed
            authProvider.setLoading(false);
            return;
          }
          
          // Get user data from Firestore
          print('Fetching user data for UID: ${userCredential.user!.uid}');
          try {
            UserModel? userData = await _userService.getUserByUid(userCredential.user!.uid);
            print('User data fetched: $userData');
            
            if (userData == null) {
              print('❌ User data is null - user document not found in Firestore');
              // Create a basic user model from Firebase user data
              userData = UserModel.fromFirebaseUser(
                userCredential.user!.uid,
                userCredential.user!.displayName ?? 'User',
                userCredential.user!.email ?? '',
              );
              print('📝 Created basic user model: $userData');
            }
            
            authProvider.updateUserModel(userData);
            print('User model updated in provider');
          } catch (e) {
            print('❌ Error fetching user data: $e');
            // Create a basic user model from Firebase user data as fallback
            final userData = UserModel.fromFirebaseUser(
              userCredential.user!.uid,
              userCredential.user!.displayName ?? 'User',
              userCredential.user!.email ?? '',
            );
            print('📝 Created fallback user model: $userData');
            authProvider.updateUserModel(userData);
            print('Fallback user model updated in provider');
          }
          
          // Show success message
          if (mounted) {
            CustomSnackBar.success(
              context,
              'Login Successful!',
            );
          }

          // Set loading to false before navigation
          authProvider.setLoading(false);

          // Navigate to home screen
          if (mounted) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (context) => HomeScreen(),
              ),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          authProvider.setLoading(false);
          authProvider.setError(e.toString());

          // here we will give snackbar for 4 sec that invalid credentials
          CustomSnackBar.error(
            context,
            'Invalid email or password. Please try again.',
          );
        }
      }
    }
  }

  // Handle forgot password
  void _handleForgotPassword() async {
    if (_emailController.text.isEmpty) {
      CustomSnackBar.warning(
        context,
        'Please enter your email address first',
      );
      return;
    }

    try {
      await _authService.resetPassword(_emailController.text.trim());
      
      // Show success message with spam prevention tips
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Password Reset Email Sent'),
          content: const Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Password reset email has been sent to your email address.'),
              const SizedBox(height: 12),
              const Text('⚠️ Important:', style: TextStyle(fontWeight: FontWeight.bold)),
              const Text('• Check your spam/junk folder'),
             
              const Text('• If not received, try again in 5 minutes'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      CustomSnackBar.error(
        context,
        e.toString(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<auth.AuthProvider>(context);
    
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(height: 40),

                  // App Logo
                  Center(
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: Color(0xFF2196F3).withOpacity(0.1),
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: Image.asset(
                          'assets/images/app_logo.png',
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),

                  SizedBox(height: 30),

                  // App Title
                  Text(
                    'SafeZone',
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF2196F3),
                    ),
                    textAlign: TextAlign.center,
                  ),

                  SizedBox(height: 8),

                  Text(
                    'Stay Safe, Stay Alert',
                    style: TextStyle(
                      fontSize: 16,
                      color: Colors.grey[600],
                    ),
                    textAlign: TextAlign.center,
                  ),

                  SizedBox(height: 50),

                  SizedBox(height: 30),

                  // Email Field
                  TextFormField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Email',
                      hintText: 'Enter your email',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your email';
                      }
                      if (!value.contains('@')) {
                        return 'Please enter a valid email';
                      }
                      return null;
                    },
                  ),

                  SizedBox(height: 20),

                  // Password Field
                  TextFormField(
                    controller: _passwordController,
                    obscureText: !_isPasswordVisible,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      hintText: 'Enter your password',
                      prefixIcon: Icon(Icons.lock_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _isPasswordVisible
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                        onPressed: () {
                          setState(() {
                            _isPasswordVisible = !_isPasswordVisible;
                          });
                        },
                      ),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'Please enter your password';
                      }
                      if (value.length < 6) {
                        return 'Password must be at least 6 characters';
                      }
                      return null;
                    },
                  ),

                  SizedBox(height: 10),

                  // Remember Me & Forgot Password Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            onChanged: (value) {
                              setState(() {
                                _rememberMe = value!;
                              });
                            },
                          ),
                          Text('Remember me'),
                        ],
                      ),
                      TextButton(
                        onPressed: _handleForgotPassword,
                        child: Text('Forgot Password?'),
                      ),
                    ],
                  ),

                  SizedBox(height: 30),

                  // Login Button
                  SizedBox(
                    height: 56,
                    child: ElevatedButton(
                      onPressed: authProvider.isLoading ? null : _handleLogin,
                      child: authProvider.isLoading
                          ? SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  Colors.white,
                                ),
                              ),
                            )
                          : Text(
                              'Login',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),

                  SizedBox(height: 20),

                  // Divider
                  Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'OR',
                          style: TextStyle(color: Colors.grey[600]),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),

                  SizedBox(height: 20),

                  // Register Button
                  OutlinedButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => RegisterScreen(),
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(color: Color(0xFF2196F3), width: 2),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(
                      'Create New Account',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                  ),

                  SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
