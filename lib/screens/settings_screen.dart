import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import 'package:safe_zone/screens/login_screen.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/settings_service.dart';
import '../services/blocked_users_service.dart';
import '../widgets/custom_snackbar.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;
  bool _locationServicesEnabled = true;
  bool _autoShareLocation = false;
  bool _soundAlerts = true;
  bool _vibrationAlerts = true;
  double _alertRadius = 1.0; // km
  bool _isLoading = false;
  final SettingsService _settingsService = SettingsService();
  final BlockedUsersService _blockedUsersService = BlockedUsersService();
  List<Map<String, dynamic>> _blockedUsers = [];

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    setState(() {
      _isLoading = true;
    });

    try {
      print('🔧 Loading settings...');
      await _settingsService.initialize();
      
      final settings = _settingsService.getAll();
      
      print('✅ Loaded settings: $settings');
      
      setState(() {
        _notificationsEnabled = _settingsService.getBool('notifications_enabled', defaultValue: true);
        _locationServicesEnabled = _settingsService.getBool('location_services_enabled', defaultValue: true);
        _autoShareLocation = _settingsService.getBool('auto_share_location', defaultValue: false);
        _soundAlerts = _settingsService.getBool('sound_alerts', defaultValue: true);
        _vibrationAlerts = _settingsService.getBool('vibration_alerts', defaultValue: true);
        _alertRadius = _settingsService.getDouble('alert_radius', defaultValue: 1.0);
        _isLoading = false;
      });
      
      // Load blocked users
      await _loadBlockedUsers();
      
      print('🎉 All settings loaded successfully!');
    } catch (e) {
      print('❌ Error loading settings: $e');
      
      // Fallback to default values if settings service fails
      setState(() {
        _notificationsEnabled = true;
        _locationServicesEnabled = true;
        _autoShareLocation = false;
        _soundAlerts = true;
        _vibrationAlerts = true;
        _alertRadius = 1.0;
        _isLoading = false;
      });
      
      if (mounted) {
        CustomSnackBar.warning(
          context,
          'Settings storage unavailable, using defaults',
        );
      }
    }
  }

  Future<void> _saveSettings() async {
    try {
      print('🔧 Saving settings...');
      
      await _settingsService.setBool('notifications_enabled', _notificationsEnabled);
      await _settingsService.setBool('location_services_enabled', _locationServicesEnabled);
      await _settingsService.setBool('auto_share_location', _autoShareLocation);
      await _settingsService.setBool('sound_alerts', _soundAlerts);
      await _settingsService.setBool('vibration_alerts', _vibrationAlerts);
      await _settingsService.setDouble('alert_radius', _alertRadius);
      
      print('🎉 All settings saved successfully!');
    } catch (e) {
      print('❌ Error saving settings: $e');
      
      if (mounted) {
        CustomSnackBar.warning(
          context,
          'Settings not saved, will use defaults for this session',
        );
      }
    }
  }

  Future<void> _toggleNotifications(bool value) async {
    setState(() {
      _notificationsEnabled = value;
    });
    await _saveSettings();
    
    if (mounted) {
      CustomSnackBar.success(
        context,
        value ? 'Notifications enabled' : 'Notifications disabled',
      );
    }
  }

  Future<void> _toggleSoundAlerts(bool value) async {
    setState(() {
      _soundAlerts = value;
    });
    await _saveSettings();
    
    if (mounted) {
      CustomSnackBar.success(
        context,
        value ? 'Sound alerts enabled' : 'Sound alerts disabled',
      );
    }
  }

  Future<void> _toggleVibrationAlerts(bool value) async {
    setState(() {
      _vibrationAlerts = value;
    });
    await _saveSettings();
    
    if (mounted) {
      CustomSnackBar.success(
        context,
        value ? 'Vibration alerts enabled' : 'Vibration alerts disabled',
      );
    }
  }

  Future<void> _toggleLocationServices(bool value) async {
    if (value) {
      // Request location permission when enabling
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          _showLocationServiceDialog();
        }
        // Don't update the toggle yet, wait for user to enable location
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            CustomSnackBar.error(context, 'Location permission denied');
          }
          // Don't save the setting if permission is denied
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          _showPermissionPermanentlyDeniedDialog();
        }
        // Don't save the setting if permission is permanently denied
        return;
      }
    } else {
      // When disabling location, also disable device location services
      try {
        // Try to open location settings so user can disable it
        //await Geolocator.openLocationSettings();
        
        if (mounted) {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.location_off, color: Colors.orange),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('Location Services'),
                  ),
                ],
              ),
              content: const Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('To fully disable location services:'),
                  const SizedBox(height: 8),
                  Text('1. Open device Settings'),
                  Text('2. Go to Location'),
                  Text('3. Turn off location services'),
                  const SizedBox(height: 12),
                  Text('This will stop all apps from accessing your location.'),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK'),
                ),
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                    Geolocator.openLocationSettings();
                  },
                  child: const Text('Open Settings'),
                ),
              ],
            ),
          );
        }
      } catch (e) {
        print('Error opening location settings: $e');
      }
    }

    // Only save the setting if we get here (permission granted or disabling)
    setState(() {
      _locationServicesEnabled = value;
    });
    await _saveSettings();
    
    if (mounted) {
      CustomSnackBar.success(
        context,
        value ? 'Location services enabled' : 'Location services disabled',
      );
    }
  }

  // Add a method to check and update location status
  Future<void> _checkLocationStatus() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission permission = await Geolocator.checkPermission();
      
      bool canUseLocation = serviceEnabled && 
          permission != LocationPermission.denied && 
          permission != LocationPermission.deniedForever;
      
      if (canUseLocation != _locationServicesEnabled) {
        setState(() {
          _locationServicesEnabled = canUseLocation;
        });
        await _saveSettings();
        
        if (mounted) {
          CustomSnackBar.info(
            context,
            canUseLocation ? 'Location services now available' : 'Location services unavailable',
          );
        }
      }
    } catch (e) {
      print('Error checking location status: $e');
    }
  }

  Future<void> _toggleAutoShareLocation(bool value) async {
    setState(() {
      _autoShareLocation = value;
    });
    await _saveSettings();
    
    if (mounted) {
      CustomSnackBar.success(
        context,
        value ? 'Auto-share location enabled' : 'Auto-share location disabled',
      );
    }
  }

  Future<void> _updateAlertRadius(double value) async {
    setState(() {
      _alertRadius = value;
    });
    await _saveSettings();
  }

  // Add debug method to view current settings
  void _showDebugInfo() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Settings Debug Info'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Current Settings:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text('Notifications: ${_notificationsEnabled ? "ON" : "OFF"}'),
              Text('Location Services: ${_locationServicesEnabled ? "ON" : "OFF"}'),
              Text('Auto-Share Location: ${_autoShareLocation ? "ON" : "OFF"}'),
              Text('Sound Alerts: ${_soundAlerts ? "ON" : "OFF"}'),
              Text('Vibration Alerts: ${_vibrationAlerts ? "ON" : "OFF"}'),
              Text('Alert Radius: ${_alertRadius.toStringAsFixed(1)} km'),
              const SizedBox(height: 16),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showLocationServiceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_off, color: Colors.orange),
            SizedBox(width: 10),
            Expanded(
              child: Text('Location Services Disabled'),
            ),
          ],
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Location services are disabled on your device.'),
            const SizedBox(height: 8),
            Text('To enable location services:'),
            const SizedBox(height: 8),
            Text('1. Open device Settings'),
            Text('2. Go to Location'),
            Text('3. Turn on location services'),
            const SizedBox(height: 12),
            Text('This will allow the app to access your location for safety features.'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await Geolocator.openLocationSettings();
              // Check location status after user returns from settings
              Future.delayed(const Duration(seconds: 2), () {
                if (mounted) {
                  _checkLocationStatus();
                }
              });
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _showPermissionPermanentlyDeniedDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.block, color: Colors.red),
            SizedBox(width: 10),
            Expanded(
              child: Text('Location Permission Permanently Denied'),
            ),
          ],
        ),
        content: const Text(
          'Location permission was permanently denied. Please enable it in app settings to use location features.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              Geolocator.openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return NoBackGesture(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Settings'),
          leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              Navigator.of(context).pop(); // This will work
            },
          ),
        ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                children: [
                  // Notifications Section
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Notifications',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    value: _notificationsEnabled,
                    onChanged: _toggleNotifications,
                    title: const Text('Enable Notifications'),
                    subtitle: const Text('Receive crime alerts and updates'),
                    secondary: const Icon(Icons.notifications),
                  ),
                  SwitchListTile(
                    value: _soundAlerts,
                    onChanged: _toggleSoundAlerts,
                    title: const Text('Sound Alerts'),
                    subtitle: const Text('Play sound for emergency alerts'),
                    secondary: const Icon(Icons.volume_up),
                  ),
                  SwitchListTile(
                    value: _vibrationAlerts,
                    onChanged: _toggleVibrationAlerts,
                    title: const Text('Vibration Alerts'),
                    subtitle: const Text('Vibrate on emergency alerts'),
                    secondary: const Icon(Icons.vibration),
                  ),
      
                  const Divider(),
      
                  // Location Services Section
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Location Services',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                  ),
                  SwitchListTile(
                    value: _locationServicesEnabled,
                    onChanged: _toggleLocationServices,
                    title: const Text('Location Services'),
                    subtitle: const Text('Allow app to access your location'),
                    secondary: const Icon(Icons.location_on),
                  ),
                  SwitchListTile(
                    value: _autoShareLocation,
                    onChanged: _toggleAutoShareLocation,
                    title: const Text('Auto-Share Location'),
                    subtitle: const Text('Share location when SOS is triggered'),
                    secondary: const Icon(Icons.share_location),
                  ),
      
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    child: Text(
                      'Alert Radius',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Row(
                      children: [
                        Expanded(
                          child: Slider(
                            value: _alertRadius,
                            min: 0.5,
                            max: 5.0,
                            divisions: 9,
                            label: '${_alertRadius.toStringAsFixed(1)} km',
                            onChanged: _updateAlertRadius,
                          ),
                        ),
                        Text('${_alertRadius.toStringAsFixed(1)} km'),
                      ],
                    ),
                  ),
      
                  const Divider(),
      
                  // Privacy Section
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Privacy & Security',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip),
                    title: const Text('Privacy Policy'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showPrivacyPolicyDialog(),
                  ),
                  ListTile(
                    leading: const Icon(Icons.security),
                    title: const Text('Terms of Service'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showTermsOfServiceDialog(),
                  ),
                  ListTile(
                    leading: const Icon(Icons.block),
                    title: const Text('Blocked Users'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      _showBlockedUsersDialog();
                    },
                  ),
      
                  const Divider(),
      
                  // App Information Section
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'App Information',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.info),
                    title: const Text('About'),
                    subtitle: const Text('SafeZone v1.0.0'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showAboutDialog(),
                  ),
                  ListTile(
                    leading: const Icon(Icons.bug_report),
                    title: const Text('Debug Info'),
                    subtitle: const Text('View settings storage details'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showDebugInfo(),
                  ),
                  ListTile(
                    leading: const Icon(Icons.help),
                    title: const Text('Help & Support'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showHelpSupportDialog(),
                  ),
                  ListTile(
                    leading: const Icon(Icons.feedback),
                    title: const Text('Send Feedback'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () => _showFeedbackDialog(),
                  ),
      
                  const Divider(),
      
                  // Danger Zone
                  const Padding(
                    padding: EdgeInsets.all(20),
                    child: Text(
                      'Danger Zone',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                    ),
                  ),
                  ListTile(
                    leading: const Icon(Icons.delete_forever, color: Colors.red),
                    title: const Text(
                      'Delete Account',
                      style: TextStyle(color: Colors.red),
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios,
                        size: 16, color: Colors.red),
                    onTap: () => _showDeleteAccountDialog(),
                  ),
      
                  const SizedBox(height: 30),
                ],
              ),
      ),
    );
  }

  void _showHelpSupportDialog() {
    final supportUrls = [
      {'title': 'Google Search', 'url': 'https://www.google.com'},

    ];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Help & Support'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('How can we help you today?', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 16),
              const Text('Quick Links:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              ...supportUrls.map((item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () {
                        _launchURL(item['url']!);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              item['url']!.startsWith('mailto') ? Icons.email : Icons.link,
                              size: 20,
                              color: Theme.of(context).primaryColor,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item['title']!,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item['url']!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.grey.shade600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.open_in_browser, size: 16, color: Colors.grey),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Tap to visit website',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ),
              )).toList(),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _launchURL(String url) async {
    try {
      final uri = Uri.parse(url);
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        CustomSnackBar.error(context, 'Could not launch URL: $url');
      }
    }
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('About SafeZone'),
        content: const SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SafeZone - Safety Alert App',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              SizedBox(height: 10),
              Text('Version: 1.0.0'),
              SizedBox(height: 10),
              Text(
                'SafeZone helps keep you and your loved ones safe by providing real-time crime alerts and emergency features.',
              ),
              SizedBox(height: 15),
              Text(
                '© SafeZone Inc.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showPrivacyPolicyDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Privacy Policy'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Your Privacy Matters',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(height: 16),
              Text(
                'Information We Collect:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Location data (with your consent)'),
              Text('• Emergency contact information'),
              Text('• App usage statistics'),
              SizedBox(height: 16),
              Text(
                'How We Use Your Information:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• To provide safety alerts'),
              Text('• To connect you with emergency services'),
              Text('• To improve app performance'),
              SizedBox(height: 16),
              Text(
                'Data Protection:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• All data is encrypted'),
              Text('• We never sell your information'),
              Text('• You control what you share'),
              SizedBox(height: 16),
              Text(
                'Your Rights:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Access your data anytime'),
              Text('• Delete your account and data'),
              Text('• Opt-out of data collection'),
              SizedBox(height: 16),
              Text(
                'Contact us at privacy@safezone.com for any privacy concerns.',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showTermsOfServiceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Terms of Service'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Terms of Use',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              SizedBox(height: 16),
              Text(
                '1. Acceptance of Terms',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('By using SafeZone, you agree to these terms.'),
              SizedBox(height: 16),
              Text(
                '2. User Responsibilities',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Use the app responsibly'),
              Text('• Report only genuine emergencies'),
              Text('• Respect other users privacy'),
              SizedBox(height: 16),
              Text(
                '3. Prohibited Uses',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• False emergency reports'),
              Text('• Harassment of other users'),
              Text('• Illegal activities'),
              SizedBox(height: 16),
              Text(
                '4. Service Availability',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Service provided "as is"'),
              Text('• We strive for 99% uptime'),
              Text('• No guarantee of continuous service'),
              SizedBox(height: 16),
              Text(
                '5. Limitation of Liability',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 8),
              Text('• Use at your own risk'),
              Text('• Not responsible for service failures'),
              Text('• Contact emergency services directly when needed'),
              SizedBox(height: 16),
              Text(
                'Questions? Contact us at support@safezone.com',
                style: TextStyle(fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showFeedbackDialog() {
    final feedbackController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send Feedback'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('We value your feedback! Please share your thoughts, suggestions, or report any issues.'),
            const SizedBox(height: 16),
            TextField(
              controller: feedbackController,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText: 'Tell us what you think...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (feedbackController.text.trim().isNotEmpty) {
                _submitFeedback(feedbackController.text.trim());
                Navigator.pop(context);
              } else {
                CustomSnackBar.error(context, 'Please enter your feedback');
              }
            },
            child: const Text('Send'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitFeedback(String feedback) async {
    try {
      // Store feedback in Firestore
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        await FirebaseFirestore.instance.collection('feedback').add({
          'userId': user.uid,
          'userEmail': user.email,
          'feedback': feedback,
          'timestamp': FieldValue.serverTimestamp(),
          'appVersion': '1.0.0',
        });
      }

      if (mounted) {
        CustomSnackBar.success(context, 'Thank you for your feedback!');
      }
    } catch (e) {
      print('Error submitting feedback: $e');
      if (mounted) {
        CustomSnackBar.error(context, 'Failed to submit feedback');
      }
    }
  }

  void _showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(
          'Delete Account',
          style: TextStyle(color: Colors.red),
        ),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to delete your account? This action cannot be undone and will permanently delete:',
            ),
            SizedBox(height: 10),
            Text('• Your profile information'),
            Text('• Emergency contacts'),
            Text('• Location sharing history'),
            Text('• All app data and preferences'),
            SizedBox(height: 10),
            Text(
              'This action is irreversible!',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          Container(
            width: 120,
            height: 50,
            
            child: ElevatedButton(
              onPressed: () async {
                bool result = await _confirmDeleteAccount();
                if (result && mounted) {
                  Navigator.pop(context);
                  Navigator.pushReplacement(
                    context,
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                  );
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
              ),
              child: const Text('Delete Account'),
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmDeleteAccount() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) {
          CustomSnackBar.error(context, 'No user logged in');
        }
        return false;
      }

      // Check if user needs re-authentication
      final lastSignInTime = user.metadata.lastSignInTime;
      final now = DateTime.now();
      final timeDifference = now.difference(lastSignInTime!);
      
      // Firebase requires recent authentication (within 5 minutes)
      if (timeDifference.inMinutes > 5) {
        Navigator.pop(context); // Close delete dialog
        _showReAuthDialog();
        return false;
      }

      // Show loading dialog
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const AlertDialog(
          content: Row(
            children: [
              CircularProgressIndicator(),
              SizedBox(width: 20),
              Text('Deleting account...'),
            ],
          ),
        ),
      );

      // Delete user data from Firestore
      final userDoc = FirebaseFirestore.instance.collection('users').doc(user.uid);
      await userDoc.delete();

      // Delete user's crime reports
      final reportsQuery = await FirebaseFirestore.instance
          .collection('crime_report')
          .where('userId', isEqualTo: user.uid)
          .get();
      
      for (var doc in reportsQuery.docs) {
        await doc.reference.delete();
      }

      // Delete Firebase Authentication user
      await user.delete();

      // Close loading dialog
      Navigator.pop(context); // Close loading dialog

      // Navigate to login screen
      if (mounted) {
        CustomSnackBar.success(context, 'Account deleted successfully');
        // AuthWrapper will automatically navigate to LoginScreen when user is deleted
      }

      return true;
    } catch (e) {
      print('Error deleting account: $e');
      
      // Close loading dialog if still open
      Navigator.of(context, rootNavigator: true).pop();
      
      if (mounted) {
        if (e.toString().contains('requires-recent-login')) {
          _showReAuthDialog();
        } else {
          CustomSnackBar.error(context, 'Failed to delete account: $e');
        }
      }

      return false;
    }
  }

  void _showReAuthDialog() {
    final passwordController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Re-authentication Required'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('For security, please enter your password to continue:'),
            const SizedBox(height: 16),
            TextField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (passwordController.text.isNotEmpty) {
                Navigator.pop(context);
                await _reAuthenticateAndDelete(passwordController.text);
              } else {
                CustomSnackBar.error(context, 'Please enter your password');
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  // Load blocked users
  Future<void> _loadBlockedUsers() async {
    try {
      print('🔒 Loading blocked users...');
      final blockedUsers = await _blockedUsersService.getBlockedUsers();
      print('🔒 Found ${blockedUsers.length} blocked users: $blockedUsers');
      if (mounted) {
        setState(() {
          _blockedUsers = blockedUsers;
        });
      }
    } catch (e) {
      print('❌ Error loading blocked users: $e');
    }
  }

  // Show blocked users dialog
  void _showBlockedUsersDialog() {
    print('🔒 Opening blocked users dialog. Current blocked users count: ${_blockedUsers.length}');
    print('🔒 Users can only VIEW blocked users, not unblock them');
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Blocked Users'),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: _blockedUsers.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.block, color: Colors.grey, size: 48),
                      const SizedBox(height: 16),
                      const Text(
                        'No blocked users yet',
                        style: TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: _blockedUsers.length,
                  itemBuilder: (context, index) {
                    final blockedUser = _blockedUsers[index];
                    print('🔒 Displaying blocked user: ${blockedUser['name']} (${blockedUser['email']}) - READ ONLY');
                    return ListTile(
                      leading: const Icon(Icons.block, color: Colors.red),
                      title: Text(blockedUser['name'] ?? 'Unknown'),
                      subtitle: Text(blockedUser['email'] ?? 'No email'),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _reAuthenticateAndDelete(String password) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null || user.email == null) {
        CustomSnackBar.error(context, 'User not found');
        return;
      }

      // Create credential
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );

      // Re-authenticate
      await user.reauthenticateWithCredential(credential);

      // Now proceed with deletion
      bool result = await _confirmDeleteAccount();
      
      if (result && mounted) {
        Navigator.popUntil(context, (route) => route.isFirst);
      }
    } catch (e) {
      print('Re-authentication error: $e');
      if (mounted) {
        CustomSnackBar.error(context, 'Invalid password. Please try again.');
      }
    }
  }
}
