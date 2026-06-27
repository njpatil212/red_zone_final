import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import 'dart:async';
import '../widgets/custom_snackbar.dart';
import '../services/crime_report_service.dart';

class OpenStreetMapScreen extends StatefulWidget {
  final double? initialLatitude;
  final double? initialLongitude;
  final String? crimeMarkerTitle;
  final String? crimeSeverity;

  const OpenStreetMapScreen({
    super.key,
    this.initialLatitude,
    this.initialLongitude,
    this.crimeMarkerTitle,
    this.crimeSeverity,
  });

  @override
  State<OpenStreetMapScreen> createState() => OpenStreetMapScreenState();
}

class OpenStreetMapScreenState extends State<OpenStreetMapScreen> {
  LatLng? _currentPosition;
  final MapController _mapController = MapController();
  bool _isLoading = true;
  List<Marker> _markers = [];
  List<Polygon> _polygons = [];
  String _currentAddress = '📍 Getting your address...';
  final CrimeReportService _crimeReportService = CrimeReportService();
  StreamSubscription<QuerySnapshot>? _crimeReportsSubscription;

  @override
  void initState() {
    super.initState();
    
    // Start listening to crime reports
    _loadCrimeReports();
    
    // If crime location is provided, add marker immediately and also get user location
    if (widget.initialLatitude != null && widget.initialLongitude != null) {
      final crimeLocation = LatLng(widget.initialLatitude!, widget.initialLongitude!);
      _addCrimeMarker(crimeLocation);
      
      // Set map center to crime location after map is rendered
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Add a small delay to ensure map is fully rendered
        Future.delayed(const Duration(milliseconds: 500), () {
          if (mounted) {
            try {
              _mapController.move(crimeLocation, 15.0);
              setState(() {
                _isLoading = false;
              });
            } catch (e) {
              print('Error moving map: $e');
              // Fallback: just set loading to false
              setState(() {
                _isLoading = false;
              });
            }
          }
        });
      });
      
      // Also get user's current location in background
      _getCurrentLocation();
    } else {
      // Delay location getting until after first frame to ensure map is rendered
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _getCurrentLocation();
        }
      });
    }
  }
  
  @override
  void dispose() {
    _crimeReportsSubscription?.cancel();
    super.dispose();
  }

  void _addCrimeMarker(LatLng location) {
    final markerColor = _getSeverityColor(widget.crimeSeverity ?? 'medium');
    final markerIcon = _getSeverityIcon(widget.crimeSeverity ?? 'medium');
    
    setState(() {
      _markers.add(
        Marker(
          point: location,
          width: 80,
          height: 80,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: markerColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  markerIcon,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  widget.crimeMarkerTitle ?? 'Crime Alert',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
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

  Future<void> _getCurrentLocation() async {
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
          _showLocationServiceDialog();
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _isLoading = false;
            });
            CustomSnackBar.error(context, 'Location permissions are denied');
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _isLoading = false;
          });
          CustomSnackBar.error(context, 'Location permissions are permanently denied. Please enable in app settings.');
        }
        return;
      }

      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      setState(() {
        _currentPosition = LatLng(position.latitude, position.longitude);
        _isLoading = false;
        _addCurrentLocationMarker();
      });

      // Get address from coordinates
      _getAddressFromCoordinates();

      // Recalculate safe zones now that we have user location
      _addSafeZones();

      // Move map to current location with a small delay to ensure map is ready
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted && _currentPosition != null) {
          _mapController.move(_currentPosition!, 15.0);
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        CustomSnackBar.error(context, 'Error getting location: ${e.toString()}');
      }
    }
  }

  void _getAddressFromCoordinates() async {
    if (_currentPosition != null) {
      // Simple user-friendly location status
      if (mounted) {
        setState(() {
          _currentAddress = '📍 Your current location';
        });
      }
    }
  }

  void _addCurrentLocationMarker() {
    if (_currentPosition != null) {
      setState(() {
        // Add current location marker to existing markers (don't replace them)
        _markers.add(
          Marker(
            point: _currentPosition!,
            width: 40,
            height: 40,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.blue.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white, width: 3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.3),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: const Icon(
                Icons.location_on,
                color: Colors.white,
                size: 24,
              ),
            ),
          ),
        );
      });
    }
  }

  void _showLocationServiceDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_off, color: Colors.red, size: 24),
            SizedBox(width: 10),
            Expanded(
              child: Text('Location Services Disabled'),
            ),
          ],
        ),
        content: const Text(
          'Location services are turned off. Please enable location services to use map feature.\n\n'
          'To enable:\n'
          '1. Go to device settings\n'
          '2. Turn on location services\n'
          '3. Return to the app',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          Container(
            height: 50,
            width: 100,
            child: ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                // Open app settings so user can enable location
                await Geolocator.openAppSettings();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2196F3),
              ),
              child: const Text('Open Settings'),
            ),
          ),
        ],
      ),
    );
  }

  void _centerOnCurrentLocation() {
    if (_currentPosition != null) {
      _mapController.move(_currentPosition!, 15.0);
      CustomSnackBar.info(context, 'Centered on your location');
    } else {
      CustomSnackBar.info(context, 'Getting your location...');
      _getCurrentLocation();
    }
  }

  void _refreshLocation() {
    setState(() {
      _isLoading = true;
      _markers.clear();
      _currentAddress = '📍 Getting your address...';
    });
    _getCurrentLocation();
    // Reload crime reports after refresh
    _loadCrimeReports();
  }
  
  void _loadCrimeReports() {
    _crimeReportsSubscription = _crimeReportService.getAllCrimeReports().listen((snapshot) {
      if (mounted) {
        _processCrimeReports(snapshot.docs);
      }
    });
  }
  
  void _processCrimeReports(List<DocumentSnapshot> reports) {
    setState(() {
      // Clear existing crime markers (keep current location marker if exists)
      _markers.removeWhere((marker) {
        // Keep current location marker (blue container with location icon)
        if (marker.child is Container) {
          final container = marker.child as Container;
          final decoration = container.decoration;
          if (decoration is BoxDecoration && 
              decoration.color?.withValues(alpha: 0.8) == Colors.blue.withValues(alpha: 0.8)) {
            return false; // Don't remove current location marker
          }
        }
        return true; // Remove all other markers
      });
      
      // Add crime report markers
      for (final report in reports) {
        final data = report.data() as Map<String, dynamic>;
        final location = data['location'] as String?;
        
        if (location != null) {
          LatLng? crimeLocation;
          String displayLocation = location;
          
          // Try to extract coordinates from location string
          if (location.contains('Lat:') && location.contains('Lng:')) {
            try {
              // Use robust regex parsing like in crime_report_service
              final latMatch = RegExp(r'Lat:\s*([+-]?\d*\.?\d+)').firstMatch(location);
              final lngMatch = RegExp(r'Lng:\s*([+-]?\d*\.?\d+)').firstMatch(location);
              
              if (latMatch != null && lngMatch != null) {
                final latitude = double.tryParse(latMatch.group(1) ?? '');
                final longitude = double.tryParse(lngMatch.group(1) ?? '');
                
                if (latitude != null && longitude != null) {
                  crimeLocation = LatLng(latitude, longitude);
                  print('Successfully parsed coordinates: Lat=$latitude, Lng=$longitude');
                  
                  // Extract just the address part for display
                  if (location.contains('(')) {
                    displayLocation = location.split('(')[0].trim();
                  }
                } else {
                  print('Failed to parse coordinate values');
                }
              } else {
                print('Coordinate pattern not found in location string');
              }
            } catch (e) {
              print('Error parsing coordinates from location string: $e');
            }
          }
          
          // If we have valid coordinates, add marker
          if (crimeLocation != null) {
            final severity = data['severity'] as String? ?? 'medium';
            final crimeType = data['crimeType'] as String? ?? 'Unknown';
            
            _addCrimeReportMarker(crimeLocation, severity, crimeType, displayLocation, report.id);
          } else {
            // Log addresses that couldn't be geocoded for debugging
            print('Skipping crime report - no valid coordinates: "$location"');
          }
        }
      }
      
      // Add safe zones (example: create some safe zones around user location if available)
      _addSafeZones();
    });
  }
  
  void _addCrimeReportMarker(LatLng location, String severity, String crimeType, String displayLocation, String reportId) {
    final markerColor = _getSeverityColor(severity);
    final markerIcon = _getSeverityIcon(severity);
    
    setState(() {
      _markers.add(
        Marker(
          point: location,
          width: 60,
          height: 80,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: markerColor,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(
                  markerIcon,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  displayLocation.length > 12 
                      ? '${displayLocation.substring(0, 9)}...'
                      : displayLocation,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
  
  void _addSafeZones() {
    setState(() {
      _polygons.clear();
      
      if (_currentPosition == null) {
        // If no current location, don't show safe zones
        return;
      }
      
      // Get all crime marker locations to avoid them
      final crimeLocations = <LatLng>[];
      for (final marker in _markers) {
        // Skip current location marker (blue)
        if (marker.child is Container) {
          final container = marker.child as Container;
          final decoration = container.decoration;
          if (decoration is BoxDecoration && 
              decoration.color?.withValues(alpha: 0.8) == Colors.blue.withValues(alpha: 0.8)) {
            continue; // Skip current location marker
          }
        }
        crimeLocations.add(marker.point);
      }
      
      // Create safe zones around current location, avoiding crime areas
      final userLat = _currentPosition!.latitude;
      final userLng = _currentPosition!.longitude;
      
      // Define grid of potential safe zone areas around user
      final safeZoneRadius = 0.005; // ~500m radius
      final gridSize = 0.015; // ~1.5km grid
      final safeZones = <List<LatLng>>[];
      
      // Check areas in a grid around user location
      for (double latOffset = -gridSize * 2; latOffset <= gridSize * 2; latOffset += gridSize) {
        for (double lngOffset = -gridSize * 2; lngOffset <= gridSize * 2; lngOffset += gridSize) {
          final centerLat = userLat + latOffset;
          final centerLng = userLng + lngOffset;
          final zoneCenter = LatLng(centerLat, centerLng);
          
          // Check if this area has any crime reports nearby
          bool hasNearbyCrime = false;
          for (final crimeLocation in crimeLocations) {
            final distance = Geolocator.distanceBetween(
              zoneCenter.latitude, 
              zoneCenter.longitude,
              crimeLocation.latitude, 
              crimeLocation.longitude,
            );
            
            // If crime is within the safe zone radius (500m + buffer), don't mark as safe
            if (distance < 550) { // 500m safe zone radius + 50m buffer
              hasNearbyCrime = true;
              break;
            }
          }
          
          // If no nearby crime, create a safe zone polygon
          if (!hasNearbyCrime) {
            final zonePoints = [
              LatLng(centerLat - safeZoneRadius, centerLng - safeZoneRadius),
              LatLng(centerLat + safeZoneRadius, centerLng - safeZoneRadius),
              LatLng(centerLat + safeZoneRadius, centerLng + safeZoneRadius),
              LatLng(centerLat - safeZoneRadius, centerLng + safeZoneRadius),
            ];
            safeZones.add(zonePoints);
          }
        }
      }
      
      // Convert to polygons
      _polygons = safeZones.map((zone) {
        return Polygon(
          points: zone,
          color: Colors.green.withValues(alpha: 0.15),
          borderStrokeWidth: 2,
          borderColor: Colors.green.withValues(alpha: 0.6),
          label: 'Safe Area',
        );
      }).toList();
      
      print('Created ${_polygons.length} safe zones around user location');
    });
  }

  @override
  Widget build(BuildContext context) {
    return NoBackGesture(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Safe Zone Map'),
          
          backgroundColor: const Color(0xFF2196F3),
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Go back',
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.my_location),
              onPressed: _centerOnCurrentLocation,
              tooltip: 'Center on my location',
            ),
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _refreshLocation,
              tooltip: 'Refresh location',
            ),
          ],
        ),
        body: _isLoading
            ? const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 20),
                    Text(
                      'Loading map...',
                      style: TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              )
            : _currentPosition == null && widget.initialLatitude == null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.location_off,
                          size: 64,
                          color: Colors.grey,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Location Unavailable',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Please enable location services to use the map',
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 24),
                        Container(
                          height: 50,
                          width: 100,
                          child: ElevatedButton.icon(
                            onPressed: _getCurrentLocation,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Try Again'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2196F3),
                              foregroundColor: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Stack(
                children: [
                  FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: _currentPosition ?? 
                          (widget.initialLatitude != null && widget.initialLongitude != null
                              ? LatLng(widget.initialLatitude!, widget.initialLongitude!)
                              : const LatLng(37.7749, -122.4194)),
                      initialZoom: 15.0,
                      minZoom: 3.0,
                      maxZoom: 18.0,
                      onTap: (tapPosition, point) {
                        CustomSnackBar.info(context, 'Location: ${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)}');
                      },
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://a.tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'org.openstreetmap.project',
                        maxZoom: 19,
                        retinaMode: false,
                      ),
                      PolygonLayer(
                        polygons: _polygons,
                      ),
                      MarkerLayer(
                        markers: _markers,
                      ),
                      RichAttributionWidget(
                        attributions: [
                          TextSourceAttribution(
                            'OpenStreetMap contributors',
                            textStyle: const TextStyle(
                              fontSize: 10,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  // Location Status Banner
                  if (_currentPosition != null || widget.initialLatitude != null)
                    Positioned(
                      top: 10,
                      left: 10,
                      right: 10,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _currentPosition != null 
                              ? Colors.green.withValues(alpha: 0.9)
                              : Colors.orange.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              _currentPosition != null ? Icons.location_on : Icons.warning,
                              color: Colors.white,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _currentPosition != null 
                                    ? _currentAddress
                                    : '🚨 ${widget.crimeMarkerTitle ?? 'Crime Alert Location'}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Map Controls
                  Positioned(
                    right: 10,
                    bottom: 100,
                    child: Column(
                      children: [
                        FloatingActionButton(
                          heroTag: "zoom_in",
                          mini: true,
                          onPressed: () {
                            _mapController.move(
                              _mapController.camera.center,
                              _mapController.camera.zoom + 1,
                            );
                          },
                          backgroundColor: Colors.white,
                          child: const Icon(Icons.add, color: Color(0xFF2196F3)),
                        ),
                        const SizedBox(height: 8),
                        FloatingActionButton(
                          heroTag: "zoom_out",
                          mini: true,
                          onPressed: () {
                            _mapController.move(
                              _mapController.camera.center,
                              _mapController.camera.zoom - 1,
                            );
                          },
                          backgroundColor: Colors.white,
                          child: const Icon(Icons.remove, color: Color(0xFF2196F3)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
        bottomSheet: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.green.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.green, width: 1),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.check_circle, color: Colors.green, size: 24),
                          SizedBox(height: 4),
                          Text(
                            'Safe Zones',
                            style: TextStyle(
                              color: Colors.green,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.blue, width: 1),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.location_on, color: Colors.blue, size: 24),
                          SizedBox(height: 4),
                          Text(
                            'Your Location',
                            style: TextStyle(
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red, width: 1),
                      ),
                      child: const Column(
                        children: [
                          Icon(Icons.warning, color: Colors.red, size: 24),
                          SizedBox(height: 4),
                          Text(
                            'Alert Areas',
                            style: TextStyle(
                              color: Colors.red,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
