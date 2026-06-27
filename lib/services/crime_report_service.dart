import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../services/notification_service.dart';

class CrimeReportService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final NotificationService _notificationService = NotificationService();

  // Copy media files to persistent storage
  Future<List<String>> _copyMediaToPersistentStorage(List<File> mediaFiles) async {
    List<String> persistentPaths = [];
    
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${appDir.path}/crime_media');
      
      if (!await mediaDir.exists()) {
        await mediaDir.create(recursive: true);
      }
      
      for (int i = 0; i < mediaFiles.length; i++) {
        final sourceFile = mediaFiles[i];
        if (!await sourceFile.exists()) {
          print('Source file does not exist: ${sourceFile.path}');
          continue;
        }
        
        final fileExtension = sourceFile.path.split('.').last.toLowerCase();
        final timestamp = DateTime.now().millisecondsSinceEpoch;
        final fileName = 'crime_${timestamp}_$i.$fileExtension';
        final destinationFile = File('${mediaDir.path}/$fileName');
        
        try {
          await sourceFile.copy(destinationFile.path);
          persistentPaths.add(destinationFile.path);
          print('Copied media file to: ${destinationFile.path}');
        } catch (e) {
          print('Error copying file $i: $e');
        }
      }
    } catch (e) {
      print('Error setting up persistent storage: $e');
    }
    
    return persistentPaths;
  }

  // Convert address to coordinates using geocoding
  Future<Location?> _getCoordinatesFromAddress(String address) async {
    try {
      // Check if address is already in coordinate format
      if (address.contains('Lat:') && address.contains('Lng:')) {
        return null; // Already coordinates, no conversion needed
      }

      print('Attempting to geocode address: "$address"');
      
      // Try multiple approaches for geocoding
      List<Location> locations = await locationFromAddress(address);
      if (locations.isNotEmpty) {
        final location = locations.first;
        print('Successfully geocoded to: Lat=${location.latitude}, Lng=${location.longitude}');
        return location;
      } else {
        print('No locations found for address: "$address"');
        
        // Try with simplified address (remove common words that might confuse geocoding)
        String simplifiedAddress = address
            .replaceAll(RegExp(r'\b(SCHOOL|COLLEGE|INSTITUTE|ACADEMY)\b', caseSensitive: false), '')
            .replaceAll(RegExp(r'\b(ENGINEERING|TECHNOLOGY|SCIENCE)\b', caseSensitive: false), '')
            .replaceAll(RegExp(r'\b(PUNE|MUMBAI|DELHI|BANGALORE)\b', caseSensitive: false), '')
            .trim();
            
        if (simplifiedAddress != address) {
          print('Trying simplified address: "$simplifiedAddress"');
          locations = await locationFromAddress(simplifiedAddress);
          if (locations.isNotEmpty) {
            final location = locations.first;
            print('Successfully geocoded simplified address to: Lat=${location.latitude}, Lng=${location.longitude}');
            return location;
          }
        }
      }
    } catch (e) {
      print('Error geocoding address "$address": $e');
    }
    return null;
  }

  Future<void> submitCrimeReport({
    required String crimeType,
    required String severity,
    required String location,
    required String description,
    required bool isAnonymous,
    List<File>? mediaFiles,
  }) async {
    try {
      final user = _auth.currentUser;
      
      // Copy media files to persistent storage
      List<String> mediaUrls = [];
      if (mediaFiles != null && mediaFiles.isNotEmpty) {
        mediaUrls = await _copyMediaToPersistentStorage(mediaFiles);
        print('Stored ${mediaUrls.length} media files in persistent storage');
      }

      final crimeReport = {
        'crimeType': crimeType,
        'severity': severity,
        'location': location,
        'description': description,
        'isAnonymous': isAnonymous,
        'userId': user?.uid, // Always store userId for internal tracking
        'userEmail': isAnonymous ? null : user?.email, // Only show email if not anonymous
        'timestamp': FieldValue.serverTimestamp(),
        'status': 'pending', // pending, under_review, resolved
        'reportId': DateTime.now().millisecondsSinceEpoch.toString(),
        'mediaUrls': mediaUrls, // Store local paths or external URLs
        'mediaCount': mediaUrls.length,
      };

      // Add the crime report to Firestore
      final docRef = await _firestore.collection('crime_report').add(crimeReport);
      
      // Extract coordinates from location or geocode address
      double? reportLatitude, reportLongitude;
      String finalLocation = location;
      
      if (location.contains('Lat:') && location.contains('Lng:')) {
        // Already in coordinate format
        try {
          // More robust coordinate parsing
          final latMatch = RegExp(r'Lat:\s*([+-]?\d*\.?\d+)').firstMatch(location);
          final lngMatch = RegExp(r'Lng:\s*([+-]?\d*\.?\d+)').firstMatch(location);
          
          if (latMatch != null && lngMatch != null) {
            reportLatitude = double.tryParse(latMatch.group(1) ?? '');
            reportLongitude = double.tryParse(lngMatch.group(1) ?? '');
            
            if (reportLatitude != null && reportLongitude != null) {
              print('Successfully parsed coordinates: Lat=$reportLatitude, Lng=$reportLongitude');
            } else {
              print('Failed to parse coordinate values');
            }
          } else {
            print('Coordinate pattern not found in location string');
          }
        } catch (e) {
          print('Error parsing coordinates: $e');
        }
      } else {
        // Try to geocode address to coordinates
        final geoLocation = await _getCoordinatesFromAddress(location);
        if (geoLocation != null) {
          reportLatitude = geoLocation.latitude;
          reportLongitude = geoLocation.longitude;
          // Update location string to include both address and coordinates
          finalLocation = '$location (Lat: ${geoLocation.latitude.toStringAsFixed(6)}, Lng: ${geoLocation.longitude.toStringAsFixed(6)})';
          
          // Update the crime report with coordinates
          await docRef.update({
            'location': finalLocation,
          });
        } else {
          // Fallback: Use default Pune coordinates if geocoding fails
          print('Geocoding failed for "$location", using default Pune coordinates');
          reportLatitude = 18.5204; // Pune coordinates
          reportLongitude = 73.8567;
          finalLocation = '$location (Lat: 18.520400, Lng: 73.856700) [Approximate Location]';
          
          // Update the crime report with approximate coordinates
          await docRef.update({
            'location': finalLocation,
          });
        }
      }
      
      // Send notifications to other users
      if (reportLatitude != null && reportLongitude != null) {
        await _notificationService.sendCrimeReportNotification(
          reportId: crimeReport['reportId'] as String,
          crimeType: crimeType,
          severity: severity,
          location: finalLocation,
          description: description,
          isAnonymous: isAnonymous,
          reportLatitude: reportLatitude,
          reportLongitude: reportLongitude,
          mediaUrls: mediaUrls,
        );
      } else {
        // For testing: send notification even without coordinates
        print('Warning: No valid coordinates found, sending test notification anyway');
        await _notificationService.sendCrimeReportNotification(
          reportId: crimeReport['reportId'] as String,
          crimeType: crimeType,
          severity: severity,
          location: finalLocation,
          description: description,
          isAnonymous: isAnonymous,
          reportLatitude: 18.5204, // Default Pune coordinates
          reportLongitude: 73.8567,
          mediaUrls: mediaUrls,
        );
      }
      
    } catch (e) {
      throw Exception('Failed to submit crime report: $e');
    }
  }

  Stream<QuerySnapshot> getUserCrimeReports(String userId) {
    return _firestore
        .collection('crime_report')
        .where('userId', isEqualTo: userId)
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot> getAllCrimeReports() {
    return _firestore
        .collection('crime_report')
        .orderBy('timestamp', descending: true)
        .snapshots();
  }

  // Fetch a specific crime report by reportId
  Future<DocumentSnapshot?> getCrimeReportByReportId(String reportId) async {
    try {
      final querySnapshot = await _firestore
          .collection('crime_report')
          .where('reportId', isEqualTo: reportId)
          .limit(1)
          .get();
      
      if (querySnapshot.docs.isNotEmpty) {
        return querySnapshot.docs.first;
      }
      return null;
    } catch (e) {
      print('Error fetching crime report: $e');
      return null;
    }
  }
}
