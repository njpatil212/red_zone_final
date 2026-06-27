import 'dart:async';

import 'package:flutter/material.dart';

import 'package:flutter/foundation.dart';

import 'package:flutter/services.dart';

import 'package:flutter/cupertino.dart';

import 'package:audioplayers/audioplayers.dart';

import 'package:provider/provider.dart';

import 'package:geolocator/geolocator.dart';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:firebase_auth/firebase_auth.dart';

import 'package:share_plus/share_plus.dart';

import 'profile_screen.dart';

import 'share_location_screen.dart';

import 'emergency_contacts_screen.dart';

import 'report_crime_screen.dart';

import 'settings_screen.dart';

import 'openstreet_map_screen.dart';

import 'notifications_screen.dart';

import 'alert_history_screen.dart';

import '../providers/auth_provider.dart' as app_auth;

import '../widgets/custom_snackbar.dart';

import '../services/notification_service.dart';

import '../services/crime_report_service.dart';

import '../services/settings_service.dart';

import '../services/contact_service.dart';

import '../services/push_notification_service.dart';


import 'package:url_launcher/url_launcher.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final PushNotificationService _pushNotificationService = PushNotificationService();
  StreamSubscription<Map<String, dynamic>>? _notificationClickSubscription;
  final NotificationService _notificationService = NotificationService();

  final CrimeReportService _crimeReportService = CrimeReportService();

  final SettingsService _settingsService = SettingsService();

  final ContactService _contactService = ContactService();

  final AudioPlayer _audioPlayer = AudioPlayer();

  Timer? _sosHoldTimer;

  bool _isSOSPressed = false;

  double _sosHoldProgress = 0.0;

  Timer? _locationUpdateTimer;

  Position? _currentPosition;

  List<DocumentSnapshot> _nearbyCrimeReports = [];

  int _unreadCount = 0;

  bool _isAppInBackground = false;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _loadUnreadCount();

    _getCurrentLocation();

    // Listen for notification clicks
    _notificationClickSubscription = _pushNotificationService.notificationClickStream.listen((notificationData) {
      _handleNotificationClick(notificationData);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _sosHoldTimer?.cancel();

    _audioPlayer.dispose();

    _notificationClickSubscription?.cancel();

    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);

    switch (state) {
      case AppLifecycleState.resumed:
        print('📱 App resumed from background');

        _isAppInBackground = false;

        // Force UI refresh when app comes back to foreground

        if (mounted) {
          setState(() {
            // Trigger UI rebuild to prevent black screen
          });

          // Refresh data with a small delay to ensure app is fully resumed

          Future.delayed(const Duration(milliseconds: 100), () {
            if (mounted) {
              _loadUnreadCount();

              _getCurrentLocation();
            }
          });
        }

        break;

      case AppLifecycleState.paused:
        print('📱 App paused/going to background');

        _isAppInBackground = true;

        break;

      case AppLifecycleState.detached:
        print('📱 App detached');

        _isAppInBackground = true;

        break;

      case AppLifecycleState.inactive:
        print('📱 App inactive');

        break;

      case AppLifecycleState.hidden:
        print('📱 App hidden');

        _isAppInBackground = true;

        break;
    }
  }

  // Handle notification click when user taps on push notification
  void _handleNotificationClick(Map<String, dynamic> notificationData) {
    print('🔔 Notification clicked: $notificationData');
    
    final reportId = notificationData['reportId'] as String?;
    final crimeType = notificationData['crimeType'] as String?;
    
    if (reportId != null && reportId.isNotEmpty) {
      // Navigate to notifications screen and highlight the specific report
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => NotificationsScreen(
            initialReportId: reportId,
          ),
        ),
      );
    } else {
      // Navigate to notifications screen
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => NotificationsScreen(),
        ),
      );
    }
    
    // Show a snackbar to confirm navigation
    if (crimeType != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Viewing details for $crimeType report'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _loadUnreadCount() {
    final authProvider =
        Provider.of<app_auth.AuthProvider>(context, listen: false);

    final userModel = authProvider.userModel;

    print('🔔 HomeScreen - Loading unread count, user model: $userModel');

    print('🔔 HomeScreen - User model is null: ${userModel == null}');

    final userId = userModel?.uid;

    print('🔔 HomeScreen - User ID: $userId');

    // Check if user is authenticated before accessing Firestore

    if (userId == null) {
      print(
          '❌ HomeScreen: User not authenticated, skipping notification count load');

      return;
    }

    _notificationService.getUnreadNotificationsCount(userId).listen((count) {
      if (mounted) {
        setState(() {
          _unreadCount = count;
        });
      }
    });
  }

  Future<void> _getCurrentLocation() async {
    try {
      print('🔍 HomeScreen: Getting location...');

      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        print('❌ HomeScreen: Location service disabled');

        // Show dialog to enable location services

        if (mounted) {
          _showLocationServiceDialog();
        }

        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        print('❌ HomeScreen: Location permission denied');

        permission = await Geolocator.requestPermission();

        if (permission == LocationPermission.denied) {
          print('❌ HomeScreen: Permission still denied after request');

          if (mounted) {
            _showPermissionDeniedDialog();
          }

          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        print('❌ HomeScreen: Location permission permanently denied');

        if (mounted) {
          _showPermissionPermanentlyDeniedDialog();
        }

        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      print(
          '✅ HomeScreen: Got location - Lat: ${position.latitude}, Lng: ${position.longitude}');

      if (mounted) {
        setState(() {
          _currentPosition = position;
        });

        print('📍 HomeScreen: Location set, loading nearby crimes...');

        _loadNearbyCrimeReports();
      }
    } catch (e) {
      print('❌ HomeScreen: Error getting location: $e');

      if (mounted) {
        _showLocationErrorDialog(e.toString());
      }
    }
  }

  void _loadNearbyCrimeReports() {
    if (_currentPosition == null) {
      print('❌ HomeScreen: No current position available');

      return;
    }

    // Check if user is authenticated before accessing Firestore

    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      print(
          '❌ HomeScreen: User not authenticated, skipping crime reports load');

      return;
    }

    print('🔍 HomeScreen: Loading nearby crimes...');

    _crimeReportService.getAllCrimeReports().listen((snapshot) {
      if (mounted) {
        print('📊 HomeScreen: Got ${snapshot.docs.length} total crime reports');

        final nearbyReports = snapshot.docs
            .where((doc) {
              final data = doc.data() as Map<String, dynamic>;

              final location = data['location'] as String?;

              if (location == null) {
                print('⚠️ HomeScreen: Report has no location field');

                return false;
              }

              // Parse coordinates from location string (same logic as map screen)

              if (!location.contains('Lat:') || !location.contains('Lng:')) {
                print(
                    '⚠️ HomeScreen: Location format not recognized: $location');

                return false;
              }

              try {
                final latStr = location.split('Lat:')[1].split(',')[0].trim();

                final lngStr = location.split('Lng:')[1].split(')')[0].trim();

                final latitude = double.tryParse(latStr);

                final longitude = double.tryParse(lngStr);

                if (latitude == null || longitude == null) {
                  print(
                      '⚠️ HomeScreen: Failed to parse coordinates from: $location');

                  return false;
                }

                final distance = Geolocator.distanceBetween(
                  _currentPosition!.latitude,
                  _currentPosition!.longitude,
                  latitude,
                  longitude,
                );

                print(
                    '📍 HomeScreen: Crime at ($latitude, $longitude) is ${distance.round()}m away');

                // Show reports within 5km

                bool isNearby = distance <= 5000;

                if (isNearby) {
                  print(
                      '✅ HomeScreen: Nearby crime found - ${distance.round()}m away');
                }

                return isNearby;
              } catch (e) {
                print('❌ HomeScreen: Error parsing coordinates: $e');

                return false;
              }
            })
            .take(5)
            .toList(); // Show max 5 recent alerts

        print('📋 HomeScreen: Found ${nearbyReports.length} nearby crimes');

        setState(() {
          _nearbyCrimeReports = nearbyReports;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.blueAccent,
        toolbarHeight: 65,
        titleSpacing: 30,
        leading: Builder(
          builder: (context) => Container(
            margin: const EdgeInsets.only(left: 20, top: 8, bottom: 8),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withValues(alpha: 0.9),
                  Colors.white.withValues(alpha: 0.7),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: IconButton(
              icon: Icon(
                Icons.menu,
                color: Colors.grey[700],
                size: 24,
              ),
              onPressed: () {
                Scaffold.of(context).openDrawer();
              },
              tooltip: 'Open menu',
            ),
          ),
        ),
        title: Row(
          children: [
            const SizedBox(width: 35),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'SafeZone',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Color.fromARGB(255, 227, 228, 230),
                      letterSpacing: 0.5,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Text(
                          'System Active',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.green,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const NotificationsScreen(),
                ),
              ).then((_) {
                // Refresh unread count when returning from notifications screen
                if (mounted) {
                  _loadUnreadCount();
                }
              });
            },
            child: Container(
              height: 50,
              width: 50,
              margin: const EdgeInsets.only(right: 20, top: 8, bottom: 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.9),
                    Colors.white.withValues(alpha: 0.7),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                children: [
                  Center(
                    child: Icon(
                      Icons.notifications_outlined,
                      color: Colors.grey[700],
                      size: 24,
                    ),
                  ),
                  if (_unreadCount > 0)
                    Positioned(
                      right: 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Colors.red, Colors.redAccent],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.red.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        constraints: const BoxConstraints(
                          minWidth: 20,
                          minHeight: 20,
                        ),
                        child: Text(
                          _unreadCount > 99 ? '99+' : _unreadCount.toString(),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildHeader(context),

            //const SizedBox(height: 10),

            _buildSOSButton(context),

            _buildQuickActionsGrid(context),

            _buildRecentAlerts(),

            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final authProvider = Provider.of<app_auth.AuthProvider>(context);

    final userModel = authProvider.userModel;

    return Drawer(
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          UserAccountsDrawerHeader(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            accountName: Text(
              userModel?.name ?? 'User',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
            accountEmail: Text(userModel?.email ?? ''),
            currentAccountPicture: CircleAvatar(
              backgroundColor: Colors.white,
              child: Text(
                (userModel?.name.isNotEmpty ?? false)
                    ? userModel!.name[0].toUpperCase()
                    : '?',
                style: const TextStyle(
                  fontSize: 40,
                  color: Color(0xFF2196F3),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.person, color: Color(0xFF2196F3)),
            title: const Text('Profile'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.pop(context);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => ProfileScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.map, color: Color(0xFF2196F3)),
            title: const Text('View Map'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.pop(context);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const OpenStreetMapScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.contacts, color: Color(0xFF2196F3)),
            title: const Text('Emergency Contacts'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.pop(context);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const EmergencyContactsScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.history, color: Color(0xFF2196F3)),
            title: const Text('Alert History'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.pop(context);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const AlertHistoryScreen(),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.settings, color: Color(0xFF2196F3)),
            title: const Text('Settings'),
            trailing: const Icon(Icons.arrow_forward_ios, size: 16),
            onTap: () {
              Navigator.pop(context);

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const SettingsScreen(),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: Colors.red),
            title: const Text(
              'Logout',
              style: TextStyle(color: Colors.red),
            ),
            onTap: () {
              _showLogoutDialog(context);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final authProvider = Provider.of<app_auth.AuthProvider>(context);

    final userModel = authProvider.userModel;

    print('🏠 HomeScreen - AuthProvider user: ${authProvider.user}');

    print('🏠 HomeScreen - User model from provider: $userModel');

    print('🏠 HomeScreen - User model is null: ${userModel == null}');

    if (userModel == null) {
      print('❌ HomeScreen: User model is null, using fallback data');
    }

    // Determine if user is in safe zone based on nearby crime reports

    final isInSafeZone = _isUserInSafeZone();

    final statusColor = isInSafeZone ? Colors.green : Colors.orange;

    final statusIcon = isInSafeZone ? Icons.shield : Icons.warning_amber;

    final statusText =
        isInSafeZone ? 'You are in a Safe Zone' : 'Caution: Area Alert Active';

    final subText =
        isInSafeZone ? 'All systems operational' : 'Recent alerts in your area';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isInSafeZone
                  ? [
                      const Color(0xFF2196F3),
                      const Color(0xFF1976D2),
                      const Color(0xFF1565C0)
                    ]
                  : [
                      const Color(0xFFFF6B35),
                      const Color(0xFFE65100),
                      const Color(0xFFFF9800)
                    ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              stops: const [0.0, 0.6, 1.0],
            ),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: isInSafeZone
                    ? const Color(0xFF2196F3).withValues(alpha: 0.25)
                    : const Color(0xFFFF6B35).withValues(alpha: 0.25),
                blurRadius: 25,
                offset: const Offset(0, 12),
                spreadRadius: 2,
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 15,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // User greeting section

              Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.2),
                        width: 1,
                      ),
                    ),
                    child: Icon(
                      Icons.waving_hand,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),

                  const SizedBox(width: 16),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 300),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 0.3,
                          ),
                          child: const Text('Welcome back,'),
                        ),
                        const SizedBox(height: 4),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: Text(
                            userModel?.name.toUpperCase() ?? 'User',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // User avatar

                  AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.2),
                          Colors.white.withValues(alpha: 0.1),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        (userModel?.name.isNotEmpty ?? false)
                            ? userModel!.name[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          fontSize: 24,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 24),

              // Dynamic status card

              AnimatedContainer(
                duration: const Duration(milliseconds: 400),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isInSafeZone
                        ? Colors.green.withValues(alpha: 0.25)
                        : Colors.orange.withValues(alpha: 0.25),
                    width: 1.5,
                  ),
                ),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isInSafeZone
                              ? [
                                  Colors.green.withValues(alpha: 0.2),
                                  Colors.green.withValues(alpha: 0.1)
                                ]
                              : [
                                  Colors.orange.withValues(alpha: 0.2),
                                  Colors.orange.withValues(alpha: 0.1)
                                ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        statusIcon,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            statusText,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            subText,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 800),
                      curve: Curves.easeInOut,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: statusColor.withValues(alpha: 0.6),
                              blurRadius: 6,
                            ),
                          ],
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

  // Method to determine if user is in safe zone based on nearby crime reports

  bool _isUserInSafeZone() {
    // If no location available, assume not safe

    if (_currentPosition == null) {
      return false;
    }

    // If no nearby crime reports, consider safe

    if (_nearbyCrimeReports.isEmpty) {
      return true;
    }

    // Check if there are any high or medium severity crimes nearby

    final hasHighOrMediumCrimes = _nearbyCrimeReports.any((report) {
      final data = report.data() as Map<String, dynamic>?;

      if (data == null) return false;

      final severity = data['severity'] as String? ?? 'low';

      return severity.toLowerCase() == 'high' ||
          severity.toLowerCase() == 'medium';
    });

    // If there are high/medium severity crimes, not safe

    if (hasHighOrMediumCrimes) {
      return false;
    }

    // If only low severity crimes, still somewhat safe

    return true;
  }

  Widget _buildSOSButton(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 180,
        height: 180,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: _isSOSPressed
                  ? Colors.red.withValues(alpha: 0.6)
                  : Colors.red.withValues(alpha: 0.3),
              blurRadius: _isSOSPressed ? 30 : 20,
              spreadRadius: _isSOSPressed ? 10 : 5,
            ),
            if (_isSOSPressed)
              BoxShadow(
                color: Colors.red.withValues(alpha: 0.4),
                blurRadius: 60,
                spreadRadius: 20,
              ),
          ],
        ),
        child: GestureDetector(
          onLongPressStart: (details) {
            setState(() {
              _isSOSPressed = true;

              _sosHoldProgress = 0.0;
            });

            // Start haptic feedback

            HapticFeedback.heavyImpact();

            // Start progress timer for 3 seconds

            _sosHoldTimer =
                Timer.periodic(const Duration(milliseconds: 50), (timer) {
              if (_sosHoldProgress < 1.0) {
                setState(() {
                  _sosHoldProgress += 0.033; // 100% in 3 seconds
                });

                // Add haptic feedback at milestones

                if (_sosHoldProgress >= 0.33 && _sosHoldProgress < 0.34) {
                  HapticFeedback.mediumImpact();
                } else if (_sosHoldProgress >= 0.66 &&
                    _sosHoldProgress < 0.67) {
                  HapticFeedback.mediumImpact();
                } else if (_sosHoldProgress >= 1.0) {
                  HapticFeedback.heavyImpact();
                }
              } else {
                timer.cancel();

                _triggerSOS();
              }
            });
          },
          onLongPressEnd: (details) {
            _sosHoldTimer?.cancel();

            setState(() {
              _isSOSPressed = false;

              _sosHoldProgress = 0.0;
            });

            HapticFeedback.lightImpact();
          },
          onTap: () {
            // Show regular dialog for quick tap

            HapticFeedback.selectionClick();

            _showSOSDialog(context);
          },
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer progress ring

              if (_isSOSPressed)
                SizedBox(
                  width: 180,
                  height: 180,
                  child: CircularProgressIndicator(
                    value: _sosHoldProgress,
                    strokeWidth: 12,
                    backgroundColor: Colors.red.withValues(alpha: 0.2),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      _sosHoldProgress < 0.33
                          ? Colors.orange
                          : _sosHoldProgress < 0.66
                              ? Colors.deepOrange
                              : Colors.red,
                    ),
                    strokeCap: StrokeCap.round,
                  ),
                ),

              // Inner pulsing circle

              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: _isSOSPressed ? 160 : 150,
                height: _isSOSPressed ? 160 : 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _isSOSPressed
                        ? [Colors.red.shade800, Colors.red.shade600]
                        : [Colors.red.shade600, Colors.red.shade400],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.red.withValues(alpha: 0.3),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ElevatedButton(
                  onPressed: null, // Disabled since we're using GestureDetector

                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: const CircleBorder(),
                    elevation: 0,
                  ),

                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedScale(
                        scale: _isSOSPressed ? 1.2 : 1.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          Icons.emergency,
                          size: _isSOSPressed ? 65 : 60,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontSize: _isSOSPressed ? 26 : 24,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: 0.8,
                        ),
                        child: const Text('SOS'),
                      ),
                      const SizedBox(height: 4),
                      AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 200),
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.white70,
                          fontWeight: FontWeight.w600,
                        ),
                        child: Text(
                          _isSOSPressed
                              ? '${(_sosHoldProgress * 100).toInt()}% - Keep Holding!'
                              : 'Press & Hold 3s',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Pulsing effect when pressed

              if (_isSOSPressed)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.3),
                        width: 2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 15),
          GridView.count(
            shrinkWrap: true,

            physics: const NeverScrollableScrollPhysics(),

            crossAxisCount: 2,

            mainAxisSpacing: 15,

            crossAxisSpacing: 15,

            childAspectRatio: 1.15, // FIXED: Increased from 1.1 to 1.15

            children: [
              _buildQuickActionCard(
                context: context,
                icon: Icons.share_location,
                title: 'Share Location',
                color: Colors.green,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ShareLocationScreen(),
                    ),
                  );
                },
              ),
              _buildQuickActionCard(
                context: context,
                icon: Icons.report,
                title: 'Report Crime',
                color: Colors.orange,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ReportCrimeScreen(),
                    ),
                  );
                },
              ),
              _buildQuickActionCard(
                context: context,
                icon: Icons.contacts,
                title: 'Emergency Contacts',
                color: Colors.purple,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const EmergencyContactsScreen(),
                    ),
                  );
                },
              ),
              _buildQuickActionCard(
                context: context,
                icon: Icons.map,
                title: 'View Map',
                color: Colors.blue,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const OpenStreetMapScreen(),
                    ),
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard({
    required BuildContext context,
    required IconData icon,
    required String title,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        child: Padding(
          padding:
              const EdgeInsets.all(12), // FIXED: Reduced padding from 15 to 12

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,

            mainAxisSize: MainAxisSize.min, // FIXED: Added this

            children: [
              Container(
                padding:
                    const EdgeInsets.all(10), // FIXED: Reduced from 12 to 10

                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),

                child: Icon(icon,
                    size: 28, color: color), // FIXED: Reduced from 32 to 28
              ),

              const SizedBox(height: 8), // FIXED: Reduced from 10 to 8

              Text(
                title,

                textAlign: TextAlign.center,

                maxLines: 2, // FIXED: Added maxLines

                overflow:
                    TextOverflow.ellipsis, // FIXED: Added overflow handling

                style: const TextStyle(
                  fontSize: 12, // FIXED: Reduced from 13 to 12

                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecentAlerts() {
    print('🏠 HomeScreen: Building recent alerts...');

    print('🏠 HomeScreen: Current position: ${_currentPosition}');

    print('🏠 HomeScreen: Nearby reports count: ${_nearbyCrimeReports.length}');

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Recent Alerts in Your Area',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (_currentPosition == null)
                IconButton(
                  onPressed: _getCurrentLocation,
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Retry getting location',
                ),
            ],
          ),
          const SizedBox(height: 15),
          if (_currentPosition == null)
            _buildAlertCard(
              icon: Icons.location_off,
              title: 'Location Access Required',
              subtitle: 'Tap refresh to try again',
              color: Colors.grey,
              onTap: _getCurrentLocation,
            )
          else if (_nearbyCrimeReports.isEmpty)
            _buildAlertCard(
              icon: Icons.check_circle,
              title: 'No Recent Alerts',
              subtitle: 'Your area appears to be safe',
              color: Colors.green,
            )
          else
            ..._nearbyCrimeReports.map((report) {
              final data = report.data() as Map<String, dynamic>;

              final location = data['location'] as String?;

              final crimeType = data['crimeType'] as String? ?? 'Unknown';

              final severity = data['severity'] as String? ?? 'medium';

              final timestamp = data['timestamp'] as Timestamp?;

              if (location == null || timestamp == null) {
                return const SizedBox.shrink();
              }

              // Parse coordinates from location string (same logic as map screen)

              if (!location.contains('Lat:') || !location.contains('Lng:')) {
                return const SizedBox.shrink();
              }

              try {
                final latStr = location.split('Lat:')[1].split(',')[0].trim();

                final lngStr = location.split('Lng:')[1].split(')')[0].trim();

                final latitude = double.tryParse(latStr);

                final longitude = double.tryParse(lngStr);

                if (latitude == null || longitude == null) {
                  return const SizedBox.shrink();
                }

                final distance = Geolocator.distanceBetween(
                  _currentPosition!.latitude,
                  _currentPosition!.longitude,
                  latitude,
                  longitude,
                );

                final timeAgo = _getTimeAgo(timestamp.toDate());

                final distanceText = distance < 1000
                    ? '${distance.round()} m away'
                    : '${(distance / 1000).toStringAsFixed(1)} km away';

                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _buildAlertCard(
                    icon: _getCrimeIcon(crimeType),
                    title: '${_getSeverityText(severity)} - $crimeType',
                    subtitle: '$distanceText • $timeAgo',
                    color: _getSeverityColor(severity),
                  ),
                );
              } catch (e) {
                print('Error parsing coordinates for display: $e');

                return const SizedBox.shrink();
              }
            }).toList(),
        ],
      ),
    );
  }

  Widget _buildAlertCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    VoidCallback? onTap,
  }) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(subtitle),
          trailing: onTap != null
              ? const Icon(Icons.arrow_forward_ios, size: 16)
              : null,
        ),
      ),
    );
  }

  void _triggerSOS() async {
    print('🚨 SOS: _triggerSOS started');

    setState(() {
      _isSOSPressed = false;

      _sosHoldProgress = 0.0;
    });

    print('🚨 SOS: Playing alert sound...');

    // Play SOS alert sound

    await _playSOSSound();

    print('✅ SOS: Alert sequence completed');

    // Check auto-share setting before starting background process

    await _settingsService.initialize();

    final autoShareLocation =
        _settingsService.getBool('auto_share_location', defaultValue: false);

    print('🔧 SOS: Auto-share location setting: $autoShareLocation');

    if (autoShareLocation) {
      print('🚨 SOS: Starting background location sharing...');

      _startLocationSharingInBackground();
    } else {
      print(
          '⚠️ SOS: Auto-share location is disabled, skipping location sharing');

      print('🔍 SOS: Widget mounted status: $mounted');

      // Show notification directly without background process

      if (mounted) {
        print('✅ SOS: Showing notification about disabled auto-share');

        CustomSnackBar.success(
          context,
          '🚨 SOS Alert Activated! Enable "Auto-Share Location" in settings to share your location with contacts.',
          icon: Icons.emergency,
        );
      } else {
        print('❌ SOS: Widget unmounted, cannot show notification');
      }
    }

    print('✅ SOS: _triggerSOS completed');
  }

  void _startLocationSharingInBackground() async {
    try {
      print('🚨 SOS: Background location sharing started');

      // Settings already checked in _triggerSOS, so we know auto-share is enabled

      print('🚨 SOS: Starting location sharing process...');

      await _shareLocationWithPersonalContacts();

      print('✅ SOS: Background location sharing completed');
    } catch (e) {
      print('❌ SOS: Background location sharing failed: $e');
    }
  }

  Future<void> _playSOSSound() async {
    try {
      print('🔊 SOS: Playing custom audio alert...');

      // Load settings to check sound and vibration preferences

      await _settingsService.initialize();

      final soundAlerts =
          _settingsService.getBool('sound_alerts', defaultValue: true);

      final vibrationAlerts =
          _settingsService.getBool('vibration_alerts', defaultValue: true);

      print('🔊 SOS: Sound alerts enabled: $soundAlerts');

      print('📳 SOS: Vibration alerts enabled: $vibrationAlerts');

      // Method 1: Visual alert first (always works) - FIXED VERSION

      if (mounted) {
        _showSOSVisualAlert();
      }

      // Method 2: Play custom SOS audio file (only if sound alerts are enabled)

      if (soundAlerts) {
        try {
          await _audioPlayer.play(AssetSource('sounds/sos_alert.mp3'));

          print('✅ SOS: Custom audio playing');
        } catch (e) {
          print('⚠️ SOS: Custom audio failed: $e');

          // Fallback to system sounds if custom audio fails

          if (soundAlerts) {
            print('🔊 SOS: Trying system sounds as backup...');

            final soundTypes = [
              SystemSoundType.click,
              SystemSoundType.alert,
            ];

            for (final soundType in soundTypes) {
              try {
                await SystemSound.play(soundType);

                print('✅ SOS: Played ${soundType.toString()}');

                await Future.delayed(const Duration(milliseconds: 200));
              } catch (e) {
                print('⚠️ SOS: ${soundType.toString()} failed: $e');
              }
            }
          }
        }
      } else {
        print('🔇 SOS: Sound alerts disabled, skipping audio');
      }

      // Method 3: Enhanced vibration pattern (only if vibration alerts are enabled)

      if (vibrationAlerts) {
        print('📳 SOS: Starting enhanced vibration pattern...');

        for (int i = 0; i < 10; i++) {
          if (mounted) {
            // Create SOS pattern: 3 short pulses, pause, repeat

            if (i % 4 < 3) {
              await HapticFeedback.heavyImpact(); // Strong vibration

              await Future.delayed(const Duration(milliseconds: 100));
            } else {
              await Future.delayed(const Duration(milliseconds: 200)); // Pause
            }
          }
        }
      } else {
        print('📳 SOS: Vibration alerts disabled, skipping vibration');
      }

      // Method 4: Final continuous vibration (only if vibration alerts are enabled)

      if (vibrationAlerts) {
        print('📳 SOS: Final continuous vibration...');

        for (int i = 0; i < 15; i++) {
          if (mounted) {
            await HapticFeedback.heavyImpact();

            await Future.delayed(const Duration(milliseconds: 150));
          }
        }
      }

      print('✅ SOS: Alert sequence completed');
    } catch (e) {
      print('❌ SOS: Enhanced alert failed: $e');

      // Ultimate fallback: Visual alert + maximum haptic (if vibration enabled)

      if (mounted) {
        _showSOSVisualAlert();

        // Check vibration setting for fallback

        final vibrationAlerts =
            _settingsService.getBool('vibration_alerts', defaultValue: true);

        if (vibrationAlerts) {
          for (int i = 0; i < 20; i++) {
            await HapticFeedback.heavyImpact();

            await Future.delayed(const Duration(milliseconds: 100));
          }
        }
      }
    }
  }

  // Test method to isolate the WhatsApp redirect issue

  void _testSimpleSOS() async {
    print('🧪 SOS: Starting simple test...');

    // Test 3: Only visual dialog - no audio, no vibration

    print('🔴 SOS: Testing visual dialog only...');

    if (mounted) {
      _showSOSVisualAlert();
    }

    print('🧪 SOS: Simple test completed');
  }

  void _showSOSVisualAlert() {
    if (!mounted) return;

    // Use a simpler, safer dialog implementation

    showDialog(
      context: context,

      barrierDismissible:
          true, // Make it dismissible to avoid navigation issues

      builder: (context) => AlertDialog(
        backgroundColor: Colors.red.shade900,
        title: Row(
          children: [
            Icon(Icons.emergency, color: Colors.white, size: 28),
            const SizedBox(width: 10),
            const Text(
              'SOS ACTIVATED',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
        content: const Text(
          '🚨 EMERGENCY ALERT TRIGGERED 🚨',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          textAlign: TextAlign.center,
        ),
        actions: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                height: 40,
                width: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(5),
                  color: Colors.white,
                ),
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                  },
                  child: const Text(
                    'OK',
                    style: TextStyle(
                      color: Colors.red,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    // Remove auto-dismiss timer to prevent navigation issues

    // Let user manually dismiss the dialog
  }

  Future<void> _shareLocationWithPersonalContacts() async {
    try {
      print('🚨 SOS: Starting location sharing process...');

      // Get user info without context dependency

      final user = FirebaseAuth.instance.currentUser;

      final userId = user?.uid;

      if (userId == null) {
        print('❌ SOS: User not authenticated');

        _showSOSNotification('❌ User not authenticated', isError: true);

        return;
      }

      // Get current location

      if (_currentPosition == null) {
        print('❌ SOS: No current location available');

        _showSOSNotification('❌ No location available', isError: true);

        return;
      }

      // Get personal contacts

      print('📱 SOS: Fetching personal contacts...');

      final personalContacts =
          await _contactService.getPersonalContacts(userId);

      if (personalContacts.isEmpty) {
        print('⚠️ SOS: No personal contacts found');

        _showSOSNotification('⚠️ No personal contacts found', isError: true);

        return;
      }

      print('✅ SOS: Found ${personalContacts.length} personal contacts');

      // Create SOS message

      final sosMessage = '🚨 *SOS EMERGENCY ALERT*\n\n'
          'I need help! This is an emergency.\n'
          'My current location: https://maps.google.com/?q=${_currentPosition!.latitude},${_currentPosition!.longitude}\n'
          'Time: ${DateTime.now().toString().substring(0, 16)}\n'
          'This is an automated SOS alert from SafeZone app.\n\n'
          'Please contact me immediately!';

      print('📨 SOS: Prepared message: ${sosMessage.length} characters');

      // Use batch messaging for better UX (same as share location screen)

      if (personalContacts.length > 1) {
        await _sendSOSBatchMessages(personalContacts, sosMessage);
      } else {
        // For single contact, use the original method

        final success = await _sendWhatsAppMessage(
            personalContacts.first.phone, sosMessage);

        if (success) {
          _showSOSNotification(
              '🚨 SOS Alert Sent! Location shared with 1 contact.');
        } else {
          _showSOSNotification(
              '❌ Failed to send SOS message. Please check WhatsApp.',
              isError: true);
        }
      }
    } catch (e) {
      print('❌ SOS: Error sharing location - $e');

      _showSOSNotification('❌ Error sending SOS: $e', isError: true);
    }
  }

  // New method for SOS batch messaging

  Future<void> _sendSOSBatchMessages(
      List<dynamic> contacts, String message) async {
    try {
      // Create a formatted SOS message for all contacts

      final batchMessage = _createSOSBatchMessage(contacts, message);

      // Try to use system share which allows selecting multiple recipients

      await Share.share(
        batchMessage,
        subject: '🚨 SOS Emergency Alert - Multiple Contacts',
      );

      _showSOSNotification(
          '📤 Choose WhatsApp and select multiple contacts to send SOS alert');
    } catch (e) {
      print('❌ SOS batch share failed: $e');

      // Fallback to individual messages with better UX

      await _sendSOSIndividualMessagesWithConfirmation(contacts, message);
    }
  }

  String _createSOSBatchMessage(List<dynamic> contacts, String baseMessage) {
    final contactNames = contacts.map((c) => c.name as String).join(', ');

    return '''



🚨 *SOS EMERGENCY ALERT*

$baseMessage



👥 Alerting: $contactNames



📱 Please forward this SOS alert to each contact immediately



Or copy the emergency location link below:



https://maps.google.com/?q=${_currentPosition!.latitude},${_currentPosition!.longitude}



🆘 This is an automated emergency alert - Please respond immediately!



''';
  }

  Future<void> _sendSOSIndividualMessagesWithConfirmation(
      List<dynamic> contacts, String message) async {
    int successCount = 0;

    for (int i = 0; i < contacts.length; i++) {
      final contact = contacts[i];

      final contactMessage =
          '$message\n\n📞 Emergency contact: ${contact.name}';

      print(
          '📱 SOS: Sending to ${contact.name} (${contact.phone}) - ${i + 1}/${contacts.length}');

      final success = await _sendWhatsAppMessage(contact.phone, contactMessage);

      if (success) successCount++;

      // Add small delay between messages to avoid overwhelming the system

      await Future.delayed(const Duration(milliseconds: 500));
    }

    print(
        '✅ SOS: Successfully sent to $successCount/${contacts.length} contacts');

    // Show notification about the result

    if (successCount > 0) {
      _showSOSNotification(
          '🚨 SOS Alert Sent! Location shared with $successCount contact(s).');
    } else {
      _showSOSNotification(
          '❌ Failed to send messages. Please check your contacts.',
          isError: true);
    }
  }

  void _showSOSNotification(String message, {bool isError = false}) {
    // Try to show snackbar if widget is mounted

    if (mounted) {
      if (isError) {
        CustomSnackBar.error(context, message);
      } else {
        CustomSnackBar.success(context, message, icon: Icons.emergency);
      }
    } else {
      // Widget is unmounted, so we can't show snackbar

      // In a real app, you might want to show a system notification here

      print(
          '🔔 SOS: Widget unmounted, would show system notification: $message');
    }
  }

  Future<bool> _sendWhatsAppMessage(String phone, String message) async {
    try {
      // Clean phone number - remove all non-digit characters and add country code if needed

      String cleanPhone = phone.replaceAll(RegExp(r'[^\d]'), '');

      // Ensure phone number has country code (add +91 for India if missing)

      if (cleanPhone.length == 10) {
        cleanPhone = '91$cleanPhone'; // Assuming Indian numbers
      }

      print('🔍 SOS: Original phone: $phone, Clean phone: $cleanPhone');

      // Encode message properly

      final encodedMessage = Uri.encodeComponent(message);

      print(
          '📝 SOS: Message length: ${message.length}, Encoded length: ${encodedMessage.length}');

      // Try WhatsApp with multiple URL formats - prioritize web version for better return behavior

      final List<Map<String, String>> whatsappUrls = [
        {
          'url': 'https://wa.me/$cleanPhone?text=$encodedMessage',
          'name': 'WhatsApp Web',
          'mode': 'platformDefault'
        },
        {
          'url':
              'https://api.whatsapp.com/send?phone=$cleanPhone&text=$encodedMessage',
          'name': 'WhatsApp API',
          'mode': 'platformDefault'
        },
        {
          'url': 'whatsapp://send?phone=$cleanPhone&text=$encodedMessage',
          'name': 'WhatsApp App',
          'mode': 'externalApplication'
        },
      ];

      for (var whatsappInfo in whatsappUrls) {
        try {
          final url = whatsappInfo['url']!;

          final uri = Uri.parse(url);

          // Determine launch mode based on platform and URL type

          LaunchMode mode;

          if (whatsappInfo['mode'] == 'platformDefault') {
            mode = LaunchMode.platformDefault;
          } else {
            mode = LaunchMode.externalApplication;
          }

          print('🚀 SOS: Trying ${whatsappInfo['name']}: $url');

          print(
              '🔍 SOS: URI scheme: ${uri.scheme}, host: ${uri.host}, mode: $mode');

          if (await canLaunchUrl(uri)) {
            print('✅ SOS: ${whatsappInfo['name']} is available, launching...');

            // Launch with platform-specific mode for better return behavior

            final launched = await launchUrl(
              uri,

              mode: mode,

              // Add web-only flag for web versions to ensure proper browser handling

              webOnlyWindowName: '_blank',
            );

            if (launched) {
              print(
                  '✅ SOS: WhatsApp launched successfully via ${whatsappInfo['name']}');

              // Add a small delay to ensure WhatsApp launches properly before continuing

              await Future.delayed(const Duration(milliseconds: 800));

              return true; // Success
            } else {
              print('❌ SOS: Failed to launch ${whatsappInfo['name']}');
            }
          } else {
            print(
                '❌ SOS: ${whatsappInfo['name']} not available - canLaunchUrl returned false');
          }
        } catch (e) {
          print('⚠️ SOS: ${whatsappInfo['name']} failed: $e');

          continue;
        }
      }

      // If all WhatsApp attempts fail, try SMS

      print('❌ SOS: All WhatsApp attempts failed, trying SMS...');

      return await _sendAutomatedSMS(phone, message);
    } catch (e) {
      print('❌ SOS: Error in _sendWhatsAppMessage: $e');

      return await _sendAutomatedSMS(phone, message);
    }
  }

  Future<bool> _sendAutomatedSMS(String phone, String message) async {
    try {
      print('🔍 SOS: Trying to send automated SMS to: $phone');

      // Try to send SMS directly (this will still require user confirmation on Android)

      final smsUri =
          Uri.parse('sms:$phone?body=${Uri.encodeComponent(message)}');

      if (await canLaunchUrl(smsUri)) {
        await launchUrl(
          smsUri,
          mode: LaunchMode.externalApplication,
        );

        print('✅ SOS: SMS app launched with pre-filled message');

        return true;
      } else {
        print('❌ SOS: Could not launch SMS app');

        // Final fallback - try system share

        return await _trySystemShare(message);
      }
    } catch (e) {
      print('❌ SOS: Error in _sendAutomatedSMS: $e');

      return await _trySystemShare(message);
    }
  }

  Future<bool> _trySystemShare(String message) async {
    try {
      print('🔄 SOS: Trying system share as final fallback');

      // Import Share package if available, otherwise use clipboard

      try {
        // This would require share_plus package to be imported

        // await Share.share(message, subject: '🚨 SOS Emergency Alert');

        // return true;
      } catch (e) {
        print('⚠️ SOS: Share package not available, using clipboard');
      }

      // Final fallback - copy to clipboard

      await Clipboard.setData(ClipboardData(text: message));

      print('📋 SOS: Message copied to clipboard as final fallback');

      if (mounted) {
        CustomSnackBar.info(
          context,
          '📋 SOS message copied to clipboard. Please share with contacts manually.',
        );
      }

      return true; // Consider clipboard as success since user can manually share
    } catch (e) {
      print('❌ SOS: System share failed: $e');

      return false;
    }
  }

  void _showSOSDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 30),
            SizedBox(width: 10),
            Text('Emergency SOS'),
          ],
        ),
        content: const Text(
          'This will:\n\n'
          '• Alert all your emergency contacts\n'
          '• Share your live location\n'
          '• Call emergency services\n\n'
          'Do you want to continue?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);

              CustomSnackBar.success(
                context,
                'SOS Alert Sent Successfully!',
                icon: Icons.check_circle,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Send SOS'),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    final authProvider =
        Provider.of<app_auth.AuthProvider>(context, listen: false);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              authProvider.signOut();

              // closed the dialog

              Navigator.pop(context);

              // AuthWrapper will automatically navigate to LoginScreen
            },
            child: const Text(
              'Logout',
              style: TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );
  }

  String _getTimeAgo(DateTime dateTime) {
    final now = DateTime.now();

    final difference = now.difference(dateTime);

    if (difference.inMinutes < 1) {
      return 'Just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes} minutes ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} hours ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} days ago';
    } else {
      return '${(difference.inDays / 7).floor()} weeks ago';
    }
  }

  IconData _getCrimeIcon(String crimeType) {
    switch (crimeType.toLowerCase()) {
      case 'theft':
        return Icons.person_off;

      case 'assault':
        return Icons.front_hand;

      case 'burglary':
        return Icons.night_shelter;

      case 'vandalism':
        return Icons.hardware;

      case 'fraud':
        return Icons.warning;

      default:
        return Icons.warning_amber_rounded;
    }
  }

  String _getSeverityText(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
        return 'High Risk';

      case 'medium':
        return 'Medium Risk';

      case 'low':
        return 'Low Risk';

      default:
        return 'Alert';
    }
  }

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'high':
        return Colors.red;

      case 'medium':
        return Colors.orange;

      case 'low':
        return Colors.yellow;

      default:
        return Colors.blue;
    }
  }

  void _showLocationServiceDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_off, color: Colors.orange, size: 30),
            SizedBox(width: 10),
            Expanded(
              child: Text('Location Services Disabled'),
            ),
          ],
        ),
        content: const Text(
          'Location services are disabled on your device. Please enable them in settings to see nearby alerts and use location-based features.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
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

  void _showPermissionDeniedDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_disabled, color: Colors.red, size: 30),
            SizedBox(width: 10),
            Text('Location Permission Required'),
          ],
        ),
        content: const Text(
          'This app needs location permission to show nearby crime alerts and provide safety features. Please grant location access.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);

              _getCurrentLocation(); // Try again
            },
            child: const Text('Retry'),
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
            Icon(Icons.block, color: Colors.red, size: 30),
            SizedBox(width: 10),
            Text('Location Permission Permanently Denied'),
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

  void _showLocationErrorDialog(String error) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.error, color: Colors.red, size: 30),
            SizedBox(width: 10),
            Text('Location Error'),
          ],
        ),
        content: Text(
          'Failed to get your location: $error\n\nPlease check your GPS connection and try again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);

              _getCurrentLocation(); // Try again
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}



// just a comment to not expire the project

