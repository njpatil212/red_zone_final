import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'push_notification_service.dart';

class NotificationService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final PushNotificationService _pushNotificationService = PushNotificationService();

  // Send notification when a new crime report is submitted
  Future<void> sendCrimeReportNotification({
    required String reportId,
    required String crimeType,
    required String severity,
    required String location,
    required String description,
    required bool isAnonymous,
    required double reportLatitude,
    required double reportLongitude,
    List<String>? mediaUrls,
  }) async {
    try {
      // Get all users to notify (you might want to filter by location later)
      // Note: This will fail until Firestore rules are updated
      final usersSnapshot = await _firestore.collection('users').get();
      
      List<String> targetUserIds = [];
      
      for (final userDoc in usersSnapshot.docs) {
        // Don't notify the person who reported the crime
        if (userDoc.id == _auth.currentUser?.uid) {
          continue;
        }

        final userData = userDoc.data();
        final userLocation = userData['currentLocation'];
        
        // Calculate distance between reporter and user (optional - for future location-based filtering)
        if (userLocation != null) {
          final userLat = userLocation['latitude'] ?? 0.0;
          final userLng = userLocation['longitude'] ?? 0.0;
          // Distance calculation available for future location-based filtering
          Geolocator.distanceBetween(
            reportLatitude,
            reportLongitude,
            userLat,
            userLng,
          );
        }

        // Add user ID to target list for push notification
        targetUserIds.add(userDoc.id);
      }

      // Send push notifications to all target users
      if (targetUserIds.isNotEmpty) {
        await _pushNotificationService.sendPushNotification(
          targetUserIds: targetUserIds,
          title: 'Crime Alert: $crimeType',
          body: _getNotificationMessage(crimeType, severity, location, isAnonymous),
          data: {
            'reportId': reportId,
            'crimeType': crimeType,
            'severity': severity,
            'location': location,
            'isAnonymous': isAnonymous.toString(),
            'type': 'crime_alert',
          },
        );
      }
    } catch (e) {
      print('Error sending notification: $e');
      
      // Fallback: Only store notification in global collection if user access fails
      try {
        final notification = {
          'title': 'Crime Alert: $crimeType',
          'body': _getNotificationMessage(crimeType, severity, location, isAnonymous),
          'reportId': reportId,
          'crimeType': crimeType,
          'severity': severity,
          'location': location,
          'isAnonymous': isAnonymous,
          'timestamp': DateTime.now().toIso8601String(),
          'isRead': false,
          'type': 'crime_alert',
          'reporterUserId': _auth.currentUser?.uid,
          'mediaUrls': mediaUrls ?? [],
          'mediaCount': mediaUrls?.length ?? 0,
        };
        
        await _firestore.collection('notifications').add(notification);
        print('Notification stored in global collection as fallback');
      } catch (fallbackError) {
        print('Fallback notification storage also failed: $fallbackError');
      }
    }
  }

  String _getNotificationMessage(
    String crimeType,
    String severity,
    String location,
    bool isAnonymous,
  ) {
    final severityEmoji = _getSeverityEmoji(severity);
    final locationText = isAnonymous ? 'Anonymous location' : location;
    
    return '$severityEmoji $crimeType reported near $locationText. '
        'Tap to view details and stay safe.';
  }

  String _getSeverityEmoji(String severity) {
    switch (severity.toLowerCase()) {
      case 'low':
        return '🟢';
      case 'medium':
        return '🟡';
      case 'high':
        return '🟠';
      case 'critical':
        return '🔴';
      default:
        return '⚠️';
    }
  }

  // Get user notifications
  Stream<QuerySnapshot> getUserNotifications(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Mark notification as read
  Future<void> markNotificationAsRead(String userId, String notificationId) async {
    try {
      await _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .doc(notificationId)
          .update({'isRead': true, 'readAt': DateTime.now().toIso8601String()});
    } catch (e) {
      print('Error marking notification as read: $e');
    }
  }

  // Get unread notifications count
  Stream<int> getUnreadNotificationsCount(String userId) {
    return _firestore
        .collection('users')
        .doc(userId)
        .collection('notifications')
        .where('isRead', isEqualTo: false)
        .snapshots()
        .map((snapshot) => snapshot.docs.length);
  }

  // Mark all notifications as read
  Future<void> markAllNotificationsAsRead(String userId) async {
    try {
      final unreadNotifications = await _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .where('isRead', isEqualTo: false)
          .get();

      final batch = _firestore.batch();
      final now = DateTime.now().toIso8601String();

      for (final doc in unreadNotifications.docs) {
        batch.update(doc.reference, {
          'isRead': true,
          'readAt': now,
        });
      }

      await batch.commit();
      print('Marked ${unreadNotifications.docs.length} notifications as read');
    } catch (e) {
      print('Error marking all notifications as read: $e');
    }
  }

  // Debug method to create a test notification
  Future<void> createTestNotification(String userId) async {
    try {
      final notification = {
        'title': '🚨 Test Alert',
        'body': 'This is a test notification to verify the system is working.',
        'reportId': 'test_${DateTime.now().millisecondsSinceEpoch}',
        'crimeType': 'Test Crime',
        'severity': 'medium',
        'location': 'Test Location',
        'description': 'Test description for notification system.',
        'isAnonymous': false,
        'timestamp': DateTime.now().toIso8601String(),
        'isRead': false,
        'distance': 0.0,
      };

      await _firestore
          .collection('users')
          .doc(userId)
          .collection('notifications')
          .add(notification);

      print('Test notification created successfully!');
    } catch (e) {
      print('Error creating test notification: $e');
    }
  }
}
