import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import '../providers/auth_provider.dart';
import '../services/user_service.dart';
import '../widgets/custom_snackbar.dart';
import '../utils/file_utils.dart';

class KeyboardAwareBottomSheet extends StatefulWidget {
  final Widget child;
  
  const KeyboardAwareBottomSheet({
    Key? key,
    required this.child,
  }) : super(key: key);

  @override
  State<KeyboardAwareBottomSheet> createState() => _KeyboardAwareBottomSheetState();
}

class _KeyboardAwareBottomSheetState extends State<KeyboardAwareBottomSheet> 
    with WidgetsBindingObserver {
  double _keyboardHeight = 0;
  
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }
  
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  
  @override
  void didChangeMetrics() {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    if (keyboardHeight != _keyboardHeight) {
      setState(() {
        _keyboardHeight = keyboardHeight;
      });
    }
  }
  
  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      margin: EdgeInsets.only(
        bottom: _keyboardHeight > 0 ? _keyboardHeight : 0,
      ),
      child: widget.child,
    );
  }
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _addressController;
  final UserService _userService = UserService();
  final ImagePicker _imagePicker = ImagePicker();
  
  // Password change controllers
  late TextEditingController _currentPasswordController;
  late TextEditingController _newPasswordController;
  late TextEditingController _confirmPasswordController;

  @override
  void initState() {
    super.initState();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final userModel = authProvider.userModel;
    
    _nameController = TextEditingController(text: userModel?.name ?? '');
    _emailController = TextEditingController(text: userModel?.email ?? '');
    _phoneController = TextEditingController(text: userModel?.phone ?? '');
    _addressController = TextEditingController(text: userModel?.address ?? '');
    
    // Initialize password controllers
    _currentPasswordController = TextEditingController();
    _newPasswordController = TextEditingController();
    _confirmPasswordController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    _currentPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final userModel = authProvider.userModel;
    
    return NoBackGesture(
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F7FA),
        appBar: AppBar(
          elevation: 0,
          backgroundColor: const Color(0xFF2196F3),
          title: const Text(
            'My Profile',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              Navigator.of(context).pop(); // This will work
            },
          ),
        ),
          centerTitle: true,
        ),
        body: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            children: [
              // Header Section with Profile
              Container(
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: Color(0xFF2196F3),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(30),
                    bottomRight: Radius.circular(30),
                  ),
                ),
                child: Column(
                  children: [
                    const SizedBox(height: 20),
                    // Profile Picture
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white,
                              width: 4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 10,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 65,
                            backgroundColor: Colors.white,
                            backgroundImage: userModel?.profileImageUrl != null
                                ? (() {
                                    try {
                                      final imageUrl = userModel!.profileImageUrl!;
                                      
                                      // Validate the image URL first
                                      if (imageUrl.isEmpty) return null;
                                      
                                      // Check if it's a valid local path
                                      if (FileUtils.isLocalPath(imageUrl)) {
                                        final file = FileUtils.getValidFile(imageUrl);
                                        // Double check if file exists and is readable
                                        if (FileUtils.fileExists(file)) {
                                          return FileImage(file);
                                        } else {
                                          // File doesn't exist, remove the invalid URL
                                          _removeInvalidProfileImage();
                                          return null;
                                        }
                                      } else if (imageUrl.startsWith('http')) {
                                        // Handle network images
                                        return NetworkImage(imageUrl) as ImageProvider;
                                      } else {
                                        // Invalid URL format, remove it
                                        _removeInvalidProfileImage();
                                        return null;
                                      }
                                    } catch (e) {
                                      // Any error loading image, remove the invalid URL
                                      if (mounted) {
                                        _removeInvalidProfileImage();
                                      }
                                      return null;
                                    }
                                  })()
                                : null,
                            child: userModel?.profileImageUrl == null
                                ? Text(
                                    userModel?.name.isNotEmpty == true
                                        ? userModel!.name[0].toUpperCase()
                                        : '?',
                                    style: TextStyle(
                                      fontSize: 48,
                                      color: const Color(0xFF2196F3),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  )
                                : null,
                          ),
                        ),
                        GestureDetector(
                          onTap: () => _pickImage(),
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF4CAF50),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: userModel?.profileImageUrl != null
                                ? const Icon(
                                    Icons.edit,
                                    color: Colors.white,
                                    size: 20,
                                  )
                                : const Icon(
                                    Icons.camera_alt,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      userModel?.name ?? 'User',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      userModel?.email ?? '',
                      style: TextStyle(
                        fontSize: 16,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                    ),
                    const SizedBox(height: 30),
                  ],
                ),
              ),
              const SizedBox(height: 30),
              
              // Profile Information Section
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile Information',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.grey[800],
                      ),
                    ),
                    const SizedBox(height: 20),
                    
                    // Modern Info Cards
                    _buildModernInfoCard(
                      icon: Icons.person_rounded,
                      title: 'Full Name',
                      value: userModel?.name ?? 'Not provided',
                      color: const Color(0xFF2196F3),
                    ),
                    _buildModernInfoCard(
                      icon: Icons.email_rounded,
                      title: 'Email Address',
                      value: userModel?.email ?? 'Not provided',
                      color: const Color(0xFF4CAF50),
                    ),
                    _buildModernInfoCard(
                      icon: Icons.phone_rounded,
                      title: 'Phone Number',
                      value: userModel?.phone ?? 'Not provided',
                      color: const Color(0xFFFF9800),
                    ),
                    _buildModernInfoCard(
                      icon: Icons.location_on_rounded,
                      title: 'Address',
                      value: userModel?.address ?? 'Not provided',
                      color: const Color(0xFF9C27B0),
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 30),
              
              // Action Button
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF2196F3).withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ElevatedButton.icon(
                  onPressed: () => _showEditBottomSheet(),
                  icon: const Icon(Icons.edit_rounded, size: 20),
                  label: const Text(
                    'Edit Profile',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModernInfoCard({
    required IconData icon,
    required String title,
    required String value,
    required Color color,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: color,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey[600],
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.arrow_forward_ios_rounded,
              color: Colors.grey[400],
              size: 16,
            ),
          ],
        ),
      ),
    );
  }

  void _showEditBottomSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => KeyboardAwareBottomSheet(
        child: Container(
          height: MediaQuery.of(context).size.height * 0.85,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(30),
              topRight: Radius.circular(30),
            ),
          ),
          child: Column(
            children: [
              // Handle Bar
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              
              // Header
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                        ),
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Icon(
                        Icons.edit_rounded,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Edit Profile',
                            style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Update your personal information',
                            style: TextStyle(
                              fontSize: 14,
                              color: Colors.grey,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close, color: Colors.grey[600]),
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                    ),
                  ],
                ),
              ),
              
              // Form Fields
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    children: [
                      _buildModernTextField(
                        controller: _nameController,
                        label: 'Full Name',
                        icon: Icons.person_rounded,
                        color: const Color(0xFF2196F3),
                      ),
                      const SizedBox(height: 20),
                      _buildModernTextField(
                        controller: _emailController,
                        label: 'Email Address',
                        icon: Icons.email_rounded,
                        color: const Color(0xFF4CAF50),
                        keyboardType: TextInputType.emailAddress,
                      ),
                      const SizedBox(height: 20),
                      _buildModernTextField(
                        controller: _phoneController,
                        label: 'Phone Number',
                        icon: Icons.phone_rounded,
                        color: const Color(0xFFFF9800),
                        keyboardType: TextInputType.phone,
                      ),
                      const SizedBox(height: 20),
                      _buildModernTextField(
                        controller: _addressController,
                        label: 'Address',
                        icon: Icons.location_on_rounded,
                        color: const Color(0xFF9C27B0),
                        maxLines: 3,
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ),
              
              // Bottom Action Buttons
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          side: BorderSide(color: Colors.grey[300]!),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          'Cancel',
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                          ),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF2196F3).withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: () async {
                            Navigator.pop(context);
                            
                            try {
                              // Get current user data from provider
                              final authProvider = Provider.of<AuthProvider>(context, listen: false);
                              final currentUser = authProvider.userModel;
                              
                              if (currentUser != null) {
                                // Create updated user model
                                final updatedUser = currentUser.copyWith(
                                  name: _nameController.text.trim(),
                                  phone: _phoneController.text.trim(),
                                  email: _emailController.text.trim(),
                                  address: _addressController.text.trim()
                                );
                                
                                // Update in database
                                await _userService.updateUser(currentUser.uid, {
                                  'name': updatedUser.name,
                                  'phone': updatedUser.phone,
                                  'email': updatedUser.email,
                                  'address': updatedUser.address,
                                });
                                
                                // Update provider
                                authProvider.updateUserModel(updatedUser);
                                
                                // Show success message
                                CustomSnackBar.success(
                                  context,
                                  'Profile updated successfully!',
                                );
                              }
                            } catch (e) {
                              CustomSnackBar.error(
                                context,
                                'Error updating profile: ${e.toString()}',
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.transparent,
                            shadowColor: Colors.transparent,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'Save Changes',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  // Pick image from camera or gallery
  Future<void> _pickImage() async {
    try {
      // Show image source dialog first
      ImageSource? source = await showDialog<ImageSource>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Select Photo Source'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt),
                title: const Text('Camera'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library),
                title: const Text('Gallery'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );

      if (source == null) return;

      // Request appropriate permission based on source
      if (source == ImageSource.camera) {
        var cameraStatus = await Permission.camera.request();
        if (!cameraStatus.isGranted) {
          CustomSnackBar.error(context, 'Camera permission is required to take photos');
          return;
        }
      } else if (source == ImageSource.gallery) {
        var storageStatus = await Permission.photos.request();
        if (!storageStatus.isGranted) {
          CustomSnackBar.error(context, 'Photo library permission is required to select photos');
          return;
        }
      }

      // Pick image
      final XFile? imageFile = await _imagePicker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );

      if (imageFile != null) {
        await _updateProfileWithLocalImage(imageFile);
      }
    } catch (e) {
      CustomSnackBar.error(context, 'Error picking image: ${e.toString()}');
    }
  }

  // Update user profile with local image path
  Future<void> _updateProfileWithLocalImage(XFile imageFile) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Text('Updating photo...'),
            ],
          ),
        ),
      );

      // Use local file path as profile image URL
      final String localImagePath = imageFile.path;

      // Update user profile in Firestore
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.userModel;
      
      if (currentUser != null) {
        await _userService.updateUser(currentUser.uid, {
          'profileImageUrl': localImagePath,
        });

        // Update local user model
        final updatedUser = currentUser.copyWith(profileImageUrl: localImagePath);
        authProvider.updateUserModel(updatedUser);

        // Close loading dialog
        Navigator.pop(context);

        CustomSnackBar.success(context, 'Profile photo updated successfully!');
      }
    } catch (e) {
      // Close loading dialog if open
      Navigator.of(context, rootNavigator: true).pop();
      
      CustomSnackBar.error(context, 'Error updating photo: ${e.toString()}');
    }
  }

  Widget _buildModernTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required Color color,
    int maxLines = 1,
    TextInputType? keyboardType,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color.withValues(alpha: 0.2),
          width: 1,
        ),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        keyboardType: keyboardType,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: color,
            fontWeight: FontWeight.w500,
          ),
          prefixIcon: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              icon,
              color: Colors.white,
              size: 20,
            ),
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 16,
          ),
        ),
      ),
    );
  }

  /// Removes invalid profile image URL from user profile
  Future<void> _removeInvalidProfileImage() async {
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final currentUser = authProvider.userModel;
      final userService = UserService();

      if (currentUser != null && currentUser.profileImageUrl != null) {
        // Clear the profile image URL in Firestore
        await userService.updateUser(currentUser.uid, {
          'profileImageUrl': null,
        });

        // Update local user model
        final updatedUser = currentUser.copyWith(profileImageUrl: null);
        authProvider.updateUserModel(updatedUser);

        if (kDebugMode) {
          print('Removed invalid profile image URL');
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error removing invalid profile image: $e');
      }
    }
  }

}
