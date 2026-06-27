import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../services/crime_report_service.dart';

class AlertHistoryScreen extends StatefulWidget {
  const AlertHistoryScreen({super.key});

  @override
  State<AlertHistoryScreen> createState() => _AlertHistoryScreenState();
}

class _AlertHistoryScreenState extends State<AlertHistoryScreen> {
  final CrimeReportService _crimeReportService = CrimeReportService();
  List<DocumentSnapshot> _allReports = [];
  List<DocumentSnapshot> _filteredReports = [];
  bool _isLoading = true;
  String _selectedFilter = 'all';
  Position? _currentPosition;

  @override
  void initState() {
    super.initState();
    _loadReports();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) return;
      }

      if (permission == LocationPermission.deniedForever) return;

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
        _filterReports(); // Re-filter reports when location is available
      }
    } catch (e) {
      print('Error getting location: $e');
    }
  }

  Future<void> _loadReports() async {
    setState(() {
      _isLoading = true;
    });

    _crimeReportService.getAllCrimeReports().listen((snapshot) {
      if (mounted) {
        setState(() {
          _allReports = snapshot.docs;
          _filterReports();
          _isLoading = false;
        });
      }
    });
  }

  void _filterReports() {
    setState(() {
      if (_selectedFilter == 'all') {
        _filteredReports = _allReports;
      } else if (_selectedFilter == 'nearby' && _currentPosition != null) {
        _filteredReports = _allReports.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final location = data['location'] as String?;
          
          if (location == null || !location.contains('Lat:') || !location.contains('Lng:')) {
            return false;
          }
          
          try {
            final latStr = location.split('Lat:')[1].split(',')[0].trim();
            final lngStr = location.split('Lng:')[1].split(')')[0].trim();
            final latitude = double.tryParse(latStr);
            final longitude = double.tryParse(lngStr);
            
            if (latitude == null || longitude == null) return false;

            final distance = Geolocator.distanceBetween(
              _currentPosition!.latitude,
              _currentPosition!.longitude,
              latitude,
              longitude,
            );

            return distance <= 5000; // Within 5km
          } catch (e) {
            return false;
          }
        }).toList();
      } else if (_selectedFilter == 'high') {
        _filteredReports = _allReports.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final severity = data['severity'] as String? ?? 'medium';
          return severity.toLowerCase() == 'high';
        }).toList();
      } else if (_selectedFilter == 'medium') {
        _filteredReports = _allReports.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final severity = data['severity'] as String? ?? 'medium';
          return severity.toLowerCase() == 'medium';
        }).toList();
      } else if (_selectedFilter == 'low') {
        _filteredReports = _allReports.where((doc) {
          final data = doc.data() as Map<String, dynamic>;
          final severity = data['severity'] as String? ?? 'medium';
          return severity.toLowerCase() == 'low';
        }).toList();
      }
    });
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
      return DateFormat('MMM dd, yyyy').format(dateTime);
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

  String _getDistanceText(String location) {
    if (_currentPosition == null || !location.contains('Lat:') || !location.contains('Lng:')) {
      return 'Unknown distance';
    }

    try {
      final latStr = location.split('Lat:')[1].split(',')[0].trim();
      final lngStr = location.split('Lng:')[1].split(')')[0].trim();
      final latitude = double.tryParse(latStr);
      final longitude = double.tryParse(lngStr);
      
      if (latitude == null || longitude == null) return 'Unknown distance';

      final distance = Geolocator.distanceBetween(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
        latitude,
        longitude,
      );

      if (distance < 1000) {
        return '${distance.round()} m away';
      } else {
        return '${(distance / 1000).toStringAsFixed(1)} km away';
      }
    } catch (e) {
      return 'Unknown distance';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alert History'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list),
            onSelected: (value) {
              setState(() {
                _selectedFilter = value;
              });
              _filterReports();
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All Alerts')),
              const PopupMenuItem(value: 'nearby', child: Text('Nearby Only')),
              const PopupMenuItem(value: 'high', child: Text('High Risk Only')),
              const PopupMenuItem(value: 'medium', child: Text('Medium Risk Only')),
              const PopupMenuItem(value: 'low', child: Text('Low Risk Only')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter chips
          Container(
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('all', 'All'),
                  const SizedBox(width: 8),
                  _buildFilterChip('nearby', 'Nearby'),
                  const SizedBox(width: 8),
                  _buildFilterChip('high', 'High'),
                  const SizedBox(width: 8),
                  _buildFilterChip('medium', 'Medium'),
                  const SizedBox(width: 8),
                  _buildFilterChip('low', 'Low'),
                ],
              ),
            ),
          ),
          // Reports list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredReports.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _filteredReports.length,
                        itemBuilder: (context, index) {
                          final report = _filteredReports[index];
                          final data = report.data() as Map<String, dynamic>;
                          final location = data['location'] as String? ?? '';
                          final crimeType = data['crimeType'] as String? ?? 'Unknown';
                          final severity = data['severity'] as String? ?? 'medium';
                          final timestamp = data['timestamp'] as Timestamp?;
                          final description = data['description'] as String? ?? '';
                          
                          if (timestamp == null) return const SizedBox.shrink();

                          return _buildAlertCard(
                            report.id,
                            crimeType,
                            severity,
                            location,
                            timestamp.toDate(),
                            description,
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String value, String label) {
    final isSelected = _selectedFilter == value;
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _selectedFilter = value;
        });
        _filterReports();
      },
      selectedColor: const Color(0xFF2196F3),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : Colors.black,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }

  Widget _buildEmptyState() {
    String message;
    IconData icon;
    
    switch (_selectedFilter) {
      case 'nearby':
        message = 'No nearby alerts found';
        icon = Icons.location_searching;
        break;
      case 'high':
        message = 'No high risk alerts found';
        icon = Icons.security;
        break;
      case 'medium':
        message = 'No medium risk alerts found';
        icon = Icons.warning_amber;
        break;
      case 'low':
        message = 'No low risk alerts found';
        icon = Icons.info;
        break;
      default:
        message = 'No alerts found';
        icon = Icons.history;
    }

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: Colors.grey[400]),
          const SizedBox(height: 16),
          Text(
            message,
            style: TextStyle(
              fontSize: 18,
              color: Colors.grey[600],
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Try changing the filter or check back later',
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAlertCard(
    String reportId,
    String crimeType,
    String severity,
    String location,
    DateTime timestamp,
    String description,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _getSeverityColor(severity).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _getCrimeIcon(crimeType),
                    color: _getSeverityColor(severity),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _getSeverityText(severity),
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: _getSeverityColor(severity),
                        ),
                      ),
                      Text(
                        crimeType,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  _getTimeAgo(timestamp),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                description,
                style: TextStyle(
                  color: Colors.grey[700],
                  fontSize: 14,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.location_on,
                  size: 16,
                  color: Colors.grey[600],
                ),
                const SizedBox(width: 4),
                Text(
                  _getDistanceText(location),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                Text(
                  DateFormat('MMM dd, HH:mm').format(timestamp),
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
