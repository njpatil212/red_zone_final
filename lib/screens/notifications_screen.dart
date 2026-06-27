import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:chewie/chewie.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import 'package:video_player/video_player.dart';
import 'dart:io';
import '../providers/auth_provider.dart';
import '../services/notification_service.dart';
import '../services/crime_report_service.dart';
import '../widgets/custom_snackbar.dart';
import '../utils/file_utils.dart';
import 'openstreet_map_screen.dart';

class VideoPlayerWidget extends StatefulWidget {
  final String videoUrl;

  const VideoPlayerWidget({super.key, required this.videoUrl});

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  VideoPlayerController? _controller;
  ChewieController? _chewieController;
  bool _isInitialized = false;
  bool _hasError = false;
  String _errorMessage = '';

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      print('Initializing video player for: ${widget.videoUrl}');
      
      // Add delay to ensure widget is fully mounted
      await Future.delayed(const Duration(milliseconds: 100));
      
      if (!mounted) return;
      
      if (widget.videoUrl.startsWith('http')) {
        _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
      } else {
        // Check if file exists before trying to load
        final file = FileUtils.getValidFile(widget.videoUrl);
        if (!await file.exists()) {
          throw Exception('Video file does not exist: ${widget.videoUrl}');
        }
        _controller = VideoPlayerController.file(file);
      }
      
      // Add listener for errors
      _controller!.addListener(() {
        if (_controller!.value.hasError) {
          print('Video player error: ${_controller!.value.errorDescription}');
          if (mounted) {
            setState(() {
              _hasError = true;
              _errorMessage = 'Video playback error: ${_controller!.value.errorDescription ?? "Unknown error"}';
            });
          }
        }
      });
      
      await _controller!.initialize();
      
      if (mounted) {
        // Create Chewie controller for better UI and controls
        _chewieController = ChewieController(
          videoPlayerController: _controller!,
          autoPlay: true,
          looping: false,
          showControls: true,
          allowMuting: true,
          allowFullScreen: true,
          allowPlaybackSpeedChanging: true,
          aspectRatio: _controller!.value.aspectRatio,
          errorBuilder: (context, errorMessage) {
            return Center(
              child: Text(
                'Error: $errorMessage',
                style: const TextStyle(color: Colors.white),
              ),
            );
          },
        );
        
        setState(() {
          _isInitialized = true;
        });
      }
    } catch (e) {
      print('Error initializing video: $e');
      if (mounted) {
        setState(() {
          _hasError = true;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  void dispose() {
    _chewieController?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            const Text(
              'Video Not Available',
              style: TextStyle(color: Colors.red, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage.contains('does not exist') 
                  ? 'This video file is no longer available. It may have been moved or deleted.'
                  : _errorMessage.isNotEmpty 
                      ? _errorMessage 
                      : 'An error occurred while loading the video.',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }

    if (!_isInitialized) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading video...'),
          ],
        ),
      );
    }

    return Chewie(
      controller: _chewieController!,
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  final String? initialReportId;
  
  const NotificationsScreen({super.key, this.initialReportId});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final NotificationService _notificationService = NotificationService();
  final CrimeReportService _crimeReportService = CrimeReportService();

  @override
  void initState() {
    super.initState();
    
    // Handle initial report ID if provided from push notification
    if (widget.initialReportId != null && widget.initialReportId!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToNotification(widget.initialReportId!);
      });
    }
  }

  // Scroll to specific notification and highlight it
  void _scrollToNotification(String reportId) {
    // This is a placeholder - you would implement actual scrolling logic
    print('🔔 Looking for notification with reportId: $reportId');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Showing details for report: $reportId'),
        duration: Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final userId = authProvider.userModel?.uid;

    if (userId == null) {
      return const Scaffold(
        body: Center(child: Text('Please log in to view notifications')),
      );
    }

    return NoBackGesture(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Notifications'),
          leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              Navigator.of(context).pop(); // This will work
            },
          ),
        ),
          actions: [
            IconButton(
              icon: const Icon(Icons.done_all),
              onPressed: () => _markAllAsRead(userId),
              tooltip: 'Mark all as read',
            ),
          ],
        ),
        body: StreamBuilder<QuerySnapshot>(
          stream: _notificationService.getUserNotifications(userId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
      
            if (snapshot.hasError) {
              return Center(
                child: Text('Error: ${snapshot.error}'),
              );
            }
      
            if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
              return const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.notifications_none,
                      size: 64,
                      color: Colors.grey,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'No notifications yet',
                      style: TextStyle(
                        fontSize: 18,
                        color: Colors.grey,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'You\'ll receive alerts about crimes reported in your area',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }
      
            final notifications = snapshot.data!.docs;
      
            return ListView.builder(
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final notification = notifications[index];
                final data = notification.data() as Map<String, dynamic>;
                final isRead = data['isRead'] ?? false;
                final timestamp = data['timestamp'] as String?;
                final type = data['type'] as String? ?? 'crime_alert';
      
                return _buildNotificationCard(
                  context,
                  notification.id,
                  data,
                  isRead,
                  timestamp,
                  type,
                  userId,
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildNotificationCard(
    BuildContext context,
    String notificationId,
    Map<String, dynamic> data,
    bool isRead,
    String? timestamp,
    String type,
    String userId,
  ) {
    final title = data['title'] as String? ?? 'Notification';
    final body = data['body'] as String? ?? '';
    final severity = data['severity'] as String? ?? 'low';
    final location = data['location'] as String? ?? '';
    final isAnonymous = data['isAnonymous'] as bool? ?? false;
    final reportId = data['reportId'] as String?;

    Color severityColor = _getSeverityColor(severity);
    IconData severityIcon = _getSeverityIcon(severity);

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: isRead ? 1 : 3,
      child: InkWell(
        onTap: () {
          _markAsRead(userId, notificationId);
          if (reportId != null) {
            _showCrimeDetails(context, reportId, data);
          }
        },
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: severityColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  severityIcon,
                  color: severityColor,
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                              color: isRead ? Colors.grey[700] : Colors.black,
                            ),
                          ),
                        ),
                        if (!isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Colors.blue,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey[600],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 14,
                          color: Colors.grey[500],
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            isAnonymous ? 'Anonymous location' : location,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[500],
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (timestamp != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            _formatTimestamp(timestamp),
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ],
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

  Color _getSeverityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'low':
        return Colors.green;
      case 'medium':
        return Colors.orange;
      case 'high':
        return Colors.deepOrange;
      case 'critical':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  IconData _getSeverityIcon(String severity) {
    switch (severity.toLowerCase()) {
      case 'low':
        return Icons.check_circle_outline;
      case 'medium':
        return Icons.warning_amber_outlined;
      case 'high':
        return Icons.warning_outlined;
      case 'critical':
        return Icons.dangerous_outlined;
      default:
        return Icons.info_outline;
    }
  }

  String _formatTimestamp(String timestamp) {
    try {
      final dateTime = DateTime.parse(timestamp);
      final now = DateTime.now();
      final difference = now.difference(dateTime);

      if (difference.inMinutes < 1) {
        return 'Just now';
      } else if (difference.inHours < 1) {
        return '${difference.inMinutes}m ago';
      } else if (difference.inDays < 1) {
        return '${difference.inHours}h ago';
      } else if (difference.inDays < 7) {
        return '${difference.inDays}d ago';
      } else {
        return DateFormat('MMM d, yyyy').format(dateTime);
      }
    } catch (e) {
      return 'Unknown time';
    }
  }

  void _markAsRead(String userId, String notificationId) {
    _notificationService.markNotificationAsRead(userId, notificationId);
  }

  void _markAllAsRead(String userId) async {
    try {
      await _notificationService.markAllNotificationsAsRead(userId);
      if (mounted) {
        CustomSnackBar.success(context, 'Marked all as read');
      }
    } catch (e) {
      if (mounted) {
        CustomSnackBar.error(context, 'Failed to mark all as read');
      }
    }
  }

  void _showCrimeDetails(BuildContext context, String reportId, Map<String, dynamic> notificationData) async {
    // Show loading dialog while fetching crime report data
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Text('Loading details...'),
          ],
        ),
      ),
    );

    try {
      // Fetch full crime report data including media URLs
      final crimeReportDoc = await _crimeReportService.getCrimeReportByReportId(reportId);
      
      // Close loading dialog
      Navigator.pop(context);

      if (crimeReportDoc == null) {
        // Show error if no data found
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Error'),
            content: const Text('Crime report details not found.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        );
        return;
      }

      final crimeReportData = crimeReportDoc.data() as Map<String, dynamic>;
      final mediaUrls = List<String>.from(crimeReportData['mediaUrls'] ?? []);

      // Show the actual details dialog with media
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(notificationData['title'] ?? 'Crime Alert'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Crime Type: ${notificationData['crimeType'] ?? 'Unknown'}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text('Severity: ${notificationData['severity'] ?? 'Unknown'}'),
                const SizedBox(height: 8),
                Text('Location: ${notificationData['location'] ?? 'Unknown'}'),
                const SizedBox(height: 8),
                if (notificationData['isAnonymous'] == true)
                  const Text('Reported by: Anonymous User')
                else
                  const Text('Reported by: Registered User'),
                
                // Show media if available
                if (mediaUrls.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Evidence:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 120,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: mediaUrls.length,
                      itemBuilder: (context, index) {
                        final mediaUrl = mediaUrls[index];
                        final isVideo = mediaUrl.toLowerCase().endsWith('.mp4') || 
                                      mediaUrl.toLowerCase().endsWith('.mov') ||
                                      mediaUrl.toLowerCase().endsWith('.avi');
                        
                        // Check if file exists for local files
                        if (!mediaUrl.startsWith('http')) {
                          final file = FileUtils.getValidFile(mediaUrl);
                          if (!FileUtils.fileExists(file)) {
                            // Show placeholder for missing files
                            return Container(
                              width: 100,
                              margin: const EdgeInsets.only(right: 8),
                              child: Stack(
                                children: [
                                  Container(
                                    width: 100,
                                    height: 100,
                                    decoration: BoxDecoration(
                                      border: Border.all(color: Colors.grey),
                                      borderRadius: BorderRadius.circular(8),
                                      color: Colors.grey[200],
                                    ),
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(Icons.file_present, color: Colors.grey, size: 32),
                                        const SizedBox(height: 4),
                                        const Text('File\nMissing', style: TextStyle(color: Colors.grey, fontSize: 10), textAlign: TextAlign.center),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }
                        }
                        
                        return Container(
                          width: 100,
                          margin: const EdgeInsets.only(right: 8),
                          child: Stack(
                            children: [
                              Container(
                                width: 100,
                                height: 100,
                                decoration: BoxDecoration(
                                  border: Border.all(color: Colors.grey),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: isVideo
                                      ? Container(
                                          color: Colors.black,
                                          child: Stack(
                                            children: [
                                              // Video thumbnail placeholder
                                              Center(
                                                child: Icon(
                                                  Icons.videocam,
                                                  color: Colors.white.withOpacity(0.7),
                                                  size: 40,
                                                ),
                                              ),
                                              // Play button overlay
                                              GestureDetector(
                                                onTap: () => _playVideo(context, mediaUrl),
                                                child: Container(
                                                  color: Colors.black.withOpacity(0.3),
                                                  child: const Center(
                                                    child: Icon(
                                                      Icons.play_circle_filled,
                                                      color: Colors.white,
                                                      size: 50,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      : FileUtils.isLocalPath(mediaUrl)
                                          ? Image.file(
                                              FileUtils.getValidFile(mediaUrl),
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) {
                                                return const Icon(
                                                  Icons.broken_image,
                                                  color: Colors.grey,
                                                  size: 40,
                                                );
                                              },
                                            )
                                          : Image.network(
                                              mediaUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (context, error, stackTrace) {
                                                return const Icon(
                                                  Icons.broken_image,
                                                  color: Colors.grey,
                                                  size: 40,
                                                );
                                              },
                                            ),
                                ),
                              ),
                              // Video indicator badge
                              if (isVideo)
                                Positioned(
                                  top: 4,
                                  left: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.red,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'VIDEO',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 8,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
                
                const SizedBox(height: 16),
                const Text(
                  'This alert was sent to keep you informed about criminal activity in your area. Please stay vigilant and report any suspicious activity.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            Container(
              height: 50,
              width: 120,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _navigateToMapWithCrimeLocation(notificationData);
                },
                child: const Text('View on Map'),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      // Close loading dialog if open
      Navigator.pop(context);
      
      // Show error dialog
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Error'),
          content: Text('Failed to load crime details: ${e.toString()}'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    }
  }

  void _navigateToMapWithCrimeLocation(Map<String, dynamic> notificationData) {
    final location = notificationData['location'] as String?;
    final crimeType = notificationData['crimeType'] as String?;
    final severity = notificationData['severity'] as String?;
    
    if (location == null) {
      CustomSnackBar.error(context, 'Location information not available');
      return;
    }

    // Extract coordinates from location string using robust regex parsing
    double? latitude, longitude;
    if (location.contains('Lat:') && location.contains('Lng:')) {
      try {
        // Use robust regex parsing like in openstreet_map_screen.dart
        final latMatch = RegExp(r'Lat:\s*([+-]?\d*\.?\d+)').firstMatch(location);
        final lngMatch = RegExp(r'Lng:\s*([+-]?\d*\.?\d+)').firstMatch(location);
        
        if (latMatch != null && lngMatch != null) {
          latitude = double.tryParse(latMatch.group(1) ?? '');
          longitude = double.tryParse(lngMatch.group(1) ?? '');
          
          if (latitude != null && longitude != null) {
            print('Successfully parsed coordinates from notification: Lat=$latitude, Lng=$longitude');
          } else {
            print('Failed to parse coordinate values from notification');
          }
        } else {
          print('Coordinate pattern not found in notification location string');
        }
      } catch (e) {
        print('Error parsing coordinates from notification location string: $e');
      }
    }

    if (latitude == null || longitude == null) {
      CustomSnackBar.error(context, 'Invalid location coordinates');
      return;
    }

    // Navigate to map with crime location
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => OpenStreetMapScreen(
          initialLatitude: latitude,
          initialLongitude: longitude,
          crimeMarkerTitle: '$crimeType Alert',
          crimeSeverity: severity ?? 'medium',
        ),
      ),
    );
  }

  void _playVideo(BuildContext context, String videoUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: Container(
          width: MediaQuery.of(context).size.width * 0.9,
          height: MediaQuery.of(context).size.height * 0.6,
          child: Column(
            children: [
              AppBar(
                title: const Text('Video Evidence'),
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              Expanded(
                child: VideoPlayerWidget(videoUrl: videoUrl),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
