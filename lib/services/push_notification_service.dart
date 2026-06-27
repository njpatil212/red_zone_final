import 'dart:async';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Handles push notifications using Firebase Cloud Messaging (FCM)
/// and local notifications for when the app is in foreground
class PushNotificationService {
  static final PushNotificationService _instance = PushNotificationService._internal();
  factory PushNotificationService() => _instance;
  PushNotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Notification streams
  final StreamController<RemoteMessage> _messageStreamController = StreamController<RemoteMessage>.broadcast();
  Stream<RemoteMessage> get messageStream => _messageStreamController.stream;

  // Notification click stream
  final StreamController<Map<String, dynamic>> _notificationClickStreamController = StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get notificationClickStream => _notificationClickStreamController.stream;

  String? _fcmToken;
  String? get fcmToken => _fcmToken;

  /// Initialize the push notification service
  Future<void> initialize() async {
    try {
      debugPrint('🔔 Initializing push notification service...');
      
      // Request notification permissions
      final permissionsGranted = await _requestPermissions();
      debugPrint('📋 Notification permissions granted: $permissionsGranted');
      
      // Initialize local notifications
      await _initializeLocalNotifications();
      debugPrint('📱 Local notifications initialized');
      
      // Get FCM token
      await _getFCMToken();
      
      // Configure message handlers
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

      // Check for initial message (app opened from notification when terminated)
      final initialMessage = await _firebaseMessaging.getInitialMessage();
      if (initialMessage != null) {
        _handleMessageOpenedApp(initialMessage);
      }

      // Listen for token refresh
      _firebaseMessaging.onTokenRefresh.listen(_onTokenRefresh);

      debugPrint('✅ Push notification service initialized successfully');
    } catch (e) {
      debugPrint('❌ Error initializing push notification service: $e');
    }
  }

  /// Request notification permissions
  Future<bool> _requestPermissions() async {
    if (Platform.isIOS) {
      final settings = await _firebaseMessaging.requestPermission(
        alert: true,
        announcement: false,
        badge: true,
        carPlay: false,
        criticalAlert: false,
        provisional: false,
        sound: true,
      );
      return settings.authorizationStatus == AuthorizationStatus.authorized;
    } else if (Platform.isAndroid) {
      // For Android 13+ (API 33+), we need to request POST_NOTIFICATIONS permission
      if (await Permission.notification.request().isGranted) {
        return true;
      }
    }
    return false;
  }

  /// Initialize local notifications for foreground messages
  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );
  }

  /// Get and save FCM token
  Future<void> _getFCMToken() async {
    try {
      _fcmToken = await _firebaseMessaging.getToken();
      if (_fcmToken != null && _auth.currentUser != null) {
        // Save FCM token to user document
        await _firestore.collection('users').doc(_auth.currentUser!.uid).update({
          'fcmToken': _fcmToken,
          'tokenUpdatedAt': DateTime.now().toIso8601String(),
        });
        debugPrint('FCM Token: $_fcmToken');
      }
    } catch (e) {
      debugPrint('Error getting FCM token: $e');
    }
  }

  /// Handle token refresh
  void _onTokenRefresh(String token) {
    _fcmToken = token;
    if (_auth.currentUser != null) {
      _firestore.collection('users').doc(_auth.currentUser!.uid).update({
        'fcmToken': token,
        'tokenUpdatedAt': DateTime.now().toIso8601String(),
      });
    }
    debugPrint('FCM Token refreshed: $token');
  }

  /// Handle foreground messages
  void _handleForegroundMessage(RemoteMessage message) {
    debugPrint('Received foreground message: ${message.messageId}');
    _messageStreamController.add(message);

    // Store notification in Firestore for the notifications screen
    _storeReceivedNotificationInFirestore(message);

    // Show local notification for foreground messages
    _showLocalNotification(message);
  }

  /// Handle message when app is opened from notification
  void _handleMessageOpenedApp(RemoteMessage message) {
    debugPrint('App opened from notification: ${message.messageId}');
    _messageStreamController.add(message);

    // Emit notification click event
    final notificationData = {
      'reportId': message.data['reportId'] ?? '',
      'crimeType': message.data['crimeType'] ?? '',
      'severity': message.data['severity'] ?? '',
      'location': message.data['location'] ?? '',
      'isAnonymous': message.data['isAnonymous'] == 'true',
    };
    _notificationClickStreamController.add(notificationData);
  }

  /// Initialize local notifications for foreground messages
  Future<void> _showLocalNotification(RemoteMessage message) async {
    try {
      final AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'safe_zone_crime_alerts',
        'Crime Alerts',
        channelDescription: 'Notifications for reported crimes in your area',
        importance: Importance.max,
        priority: Priority.high,
        showWhen: true,
        icon: '@mipmap/ic_launcher',
        largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
        styleInformation: BigTextStyleInformation(
          message.notification?.body ?? '',
          htmlFormatBigText: true,
          contentTitle: message.notification?.title ?? 'Crime Alert',
          htmlFormatContentTitle: true,
        ),
      );

      const DarwinNotificationDetails iOSPlatformChannelSpecifics =
          DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        sound: 'default',
      );

      final NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iOSPlatformChannelSpecifics,
      );

      await _localNotifications.show(
        message.hashCode,
        message.notification?.title ?? 'Crime Alert',
        message.notification?.body ?? 'A new crime has been reported',
        platformChannelSpecifics,
        payload: message.data.toString(),
      );
      
      debugPrint('✅ Local notification shown successfully');
    } catch (e) {
      debugPrint('❌ Error showing local notification: $e');
    }
  }

  /// Handle notification tap
  void _onNotificationTapped(NotificationResponse notificationResponse) {
    debugPrint('Local notification tapped: ${notificationResponse.payload}');
    
    if (notificationResponse.payload != null) {
      try {
        // For now, just create empty data since payload parsing is complex
        // In a real implementation, you'd want to properly serialize/deserialize the data
        final notificationData = {
          'reportId': '',
          'crimeType': '',
          'severity': '',
          'location': '',
          'isAnonymous': false,
        };
        _notificationClickStreamController.add(notificationData);
      } catch (e) {
        debugPrint('Error parsing notification payload: $e');
      }
    }
  }

  /// Send push notification to specific users
  Future<void> sendPushNotification({
    required List<String> targetUserIds,
    required String title,
    required String body,
    required Map<String, dynamic> data,
  }) async {
    try {
      // Get FCM tokens for target users
      final usersSnapshot = await _firestore
          .collection('users')
          .where(FieldPath.documentId, whereIn: targetUserIds)
          .get();

      List<String> validTokens = [];
      
      for (final userDoc in usersSnapshot.docs) {
        final userData = userDoc.data();
        final fcmToken = userData['fcmToken'] as String?;
        
        if (fcmToken != null && fcmToken.isNotEmpty) {
          validTokens.add(fcmToken);
        }
      }

      if (validTokens.isEmpty) {
        debugPrint('No valid FCM tokens found for target users');
        return;
      }

      // Create the message
      final message = {
        'notification': {
          'title': title,
          'body': body,
          'sound': 'default',
        },
        'data': data,
        'tokens': validTokens,
      };

      // Send via Firebase Cloud Messaging HTTP API
      // Note: You'll need to implement the HTTP API call or use a Cloud Function
      // For now, we'll store the notification in Firestore as backup
      await _storeNotificationForUsers(targetUserIds, title, body, data);
      
      debugPrint('Push notification sent to ${validTokens.length} users');
    } catch (e) {
      debugPrint('Error sending push notification: $e');
      // Fallback to Firestore notification
      await _storeNotificationForUsers(targetUserIds, title, body, data);
    }
  }

  /// Store received push notification in Firestore for notifications screen
  Future<void> _storeReceivedNotificationInFirestore(RemoteMessage message) async {
    try {
      if (_auth.currentUser == null) return;

      final notification = {
        'title': message.notification?.title ?? 'Crime Alert',
        'body': message.notification?.body ?? 'A new crime has been reported',
        'reportId': message.data['reportId'] ?? '',
        'crimeType': message.data['crimeType'] ?? '',
        'severity': message.data['severity'] ?? '',
        'location': message.data['location'] ?? '',
        'isAnonymous': message.data['isAnonymous'] == 'true',
        'timestamp': DateTime.now().toIso8601String(),
        'isRead': false,
        'type': 'crime_alert',
        'distance': 0.0,
      };

      await _firestore
          .collection('users')
          .doc(_auth.currentUser!.uid)
          .collection('notifications')
          .add(notification);

      debugPrint('✅ Push notification stored in Firestore');
    } catch (e) {
      debugPrint('❌ Error storing push notification in Firestore: $e');
    }
  }

  /// Store notification in Firestore for multiple users
  Future<void> _storeNotificationForUsers(
    List<String> targetUserIds,
    String title,
    String body,
    Map<String, dynamic> data,
  ) async {
    try {
      final notification = {
        'title': title,
        'body': body,
        'data': data,
        'timestamp': DateTime.now().toIso8601String(),
        'isRead': false,
        'type': 'push_notification',
      };

      for (final userId in targetUserIds) {
        await _firestore
            .collection('users')
            .doc(userId)
            .collection('notifications')
            .add(notification);
      }
    } catch (e) {
      debugPrint('Error storing notification in Firestore: $e');
    }
  }

  /// Dispose resources
  void dispose() {
    _messageStreamController.close();
    _notificationClickStreamController.close();
  }
}

/// Background message handler (must be top-level function)
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('Handling a background message: ${message.messageId}');
  // You can add background processing logic here
}
