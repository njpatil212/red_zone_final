# Firebase Firestore Setup Guide for Push Notifications

## Quick Setup Steps

### 1. Update Firestore Rules

1. Go to [Firebase Console](https://console.firebase.google.com/)
2. Select your project: `safety-alert-app-7d598`
3. Navigate to **Firestore Database** → **Rules**
4. Replace the existing rules with the updated rules below
5. Click **Publish**

### Updated Firestore Rules

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users collection rules
    match /users/{userId} {
      // Allow create if user is authenticated
      allow create: if request.auth != null;
      
      // Allow update if user is authenticated and updating their own profile
      allow update: if request.auth != null && request.auth.uid == userId;
      
      // Allow read if user is authenticated
      allow get: if request.auth != null;
      
      // Notifications subcollection rules
      match /notifications/{notificationId} {
        // Allow read, list if user is authenticated and accessing their own notifications
        allow read, list: if request.auth != null && request.auth.uid == userId;
        
        // Allow create, update, delete if user is authenticated and managing their own notifications
        allow create, update, delete: if request.auth != null && request.auth.uid == userId;
      }
    }
    
    // Allow list access to users collection for email lookup
    match /users {
      allow list: if true;
    }
    
    // All other collections - allow authenticated users
    match /emergency_contacts/{contactId} {
      allow read, create, update, delete, list: if request.auth != null;
    }
    
    match /crime_report/{reportId} {
      allow read, create, update, delete, list: if request.auth != null;
    }
    
    match /blocked_users/{blockedUserId} {
      allow read, create, update, delete, list: if request.auth != null;
    }
    
    match /notifications/{notificationId} {
      allow read, create, update, delete, list: if request.auth != null;
    }
  }
}
```

### 2. Enable Cloud Messaging

1. In Firebase Console, go to **Project Settings** → **Cloud Messaging**
2. Ensure Cloud Messaging API is enabled
3. Copy your Server Key if needed for backend integration

### 3. Test Push Notifications

1. Run the app
2. Look for the floating action button (🔔) on the home screen
3. Tap it to test the push notification service
4. Check console logs for results

## How Push Notifications Work

### Current Implementation
- ✅ FCM token management
- ✅ Local notifications for foreground messages
- ✅ Notification click handling
- ✅ Error handling with fallback to Firestore

### Notification Flow
1. User reports a crime
2. System gets all users' FCM tokens
3. Sends push notifications to relevant users
4. If app is closed → Shows system notification
5. If app is open → Shows local notification
6. User taps notification → Opens app to crime details

### Testing Scenarios
1. **App Open**: Test with the floating action button
2. **App Closed**: Report a crime from another device
3. **App Background**: Put app in background, then report a crime

## Troubleshooting

### If notifications don't appear:
1. Check if Firestore rules are published
2. Verify FCM token is generated (check console logs)
3. Ensure app has notification permissions
4. Test on real device (not emulator)

### Common Issues:
- **Permission Denied**: Firestore rules not updated
- **No Token**: Check Firebase project configuration
- **Background Issues**: Test on physical device

## Production Deployment

For production:
1. Upload app to Google Play Console
2. Configure production FCM settings
3. Test with multiple real devices
4. Monitor notification delivery rates

## Support

If you need help:
1. Check console logs for error messages
2. Verify Firebase project setup
3. Test with different user accounts
4. Ensure proper network connectivity
