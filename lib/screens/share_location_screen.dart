import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:safe_zone/screens/NoBackGesture.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import '../widgets/custom_snackbar.dart';
import '../providers/contact_provider.dart';
import '../models/contact_model.dart';

class ShareLocationScreen extends StatefulWidget {
  const ShareLocationScreen({super.key});

  @override
  State<ShareLocationScreen> createState() => _ShareLocationScreenState();
}

class _ShareLocationScreenState extends State<ShareLocationScreen> {
  bool _isSharingLocation = false;
  int _selectedDuration = 30; // minutes
  LatLng? _currentLocation;
  String _currentAddress = 'Getting location...';
  Timer? _sharingTimer;
  Timer? _countdownTimer;
  int _remainingMinutes = 0;
  
  // Track selected contacts by their IDs
  final Set<String> _selectedContactIds = <String>{};

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
    // Initialize contacts from Firebase
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<ContactProvider>(context, listen: false).initializeContacts();
    });
  }

  @override
  void dispose() {
    _sharingTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _getCurrentLocation() async {
    try {
      print('📍 Getting location...');
      
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      print('📍 Location service enabled: $serviceEnabled');
      
      if (!serviceEnabled) {
        if (mounted) {
          setState(() {
            _currentAddress = 'Location services are disabled. Please enable GPS.';
          });
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      print('📍 Current permission: $permission');
      
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        print('📍 Permission after request: $permission');
        
        if (permission == LocationPermission.denied) {
          if (mounted) {
            setState(() {
              _currentAddress = 'Location permissions denied. Please grant permission.';
            });
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          setState(() {
            _currentAddress = 'Location permissions permanently denied. Please enable in settings.';
          });
        }
        return;
      }

      print('📍 Getting current position...');
      Position position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 10),
      );
      
      print('📍 Position obtained: Lat=${position.latitude}, Lon=${position.longitude}');

      if (mounted) {
        setState(() {
          _currentLocation = LatLng(position.latitude, position.longitude);
          _currentAddress = 'Lat: ${position.latitude.toStringAsFixed(4)}°, Long: ${position.longitude.toStringAsFixed(4)}°';
        });
        print('📍 Location updated successfully');
      }
    } catch (e) {
      print('❌ Location error: $e');
      String errorMessage = 'Error getting location';
      
      if (e.toString().contains('timeout')) {
        errorMessage = 'Location request timed out. Please try again.';
      } else if (e.toString().contains('permission')) {
        errorMessage = 'Location permission required. Please check settings.';
      } else if (e.toString().contains('disabled')) {
        errorMessage = 'Location services disabled. Please enable GPS.';
      } else {
        errorMessage = 'Location error: ${e.toString()}';
      }
      
      if (mounted) {
        setState(() {
          _currentAddress = errorMessage;
        });
      }
    }
  }

  Future<void> _sendWhatsAppMessage(String phone, String message) async {
    try {
      // Clean phone number - remove all non-digit characters and add country code if needed
      String cleanPhone = phone.replaceAll(RegExp(r'[^\d]'), '');
      
      // Ensure phone number has country code (add +91 for India if missing)
      if (cleanPhone.length == 10) {
        cleanPhone = '91$cleanPhone'; // Assuming Indian numbers
      }
      
      print('🔍 Trying to send WhatsApp message to: +$cleanPhone');
      
      // Try WhatsApp with multiple URL formats
      final List<Map<String, String>> whatsappUrls = [
        {'url': 'https://wa.me/$cleanPhone?text=${Uri.encodeComponent(message)}', 'name': 'WhatsApp Web'},
        {'url': 'https://api.whatsapp.com/send?phone=$cleanPhone&text=${Uri.encodeComponent(message)}', 'name': 'WhatsApp API'},
        {'url': 'whatsapp://send?phone=$cleanPhone&text=${Uri.encodeComponent(message)}', 'name': 'WhatsApp App'},
      ];
      
      bool whatsappLaunched = false;
      
      for (var whatsappInfo in whatsappUrls) {
        try {
          final uri = Uri.parse(whatsappInfo['url']!);
          print('🚀 Trying ${whatsappInfo['name']}: ${whatsappInfo['url']}');
          
          if (await canLaunchUrl(uri)) {
            await launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
            );
            whatsappLaunched = true;
            print('✅ WhatsApp launched successfully via ${whatsappInfo['name']}');
            
            if (mounted) {
              CustomSnackBar.success(context, 'WhatsApp opened with message ready to send!');
            }
            break; // Break instead of return to continue with next contact
          } else {
            print('❌ ${whatsappInfo['name']} not available');
          }
        } catch (e) {
          print('⚠️ ${whatsappInfo['name']} failed: $e');
          continue;
        }
      }
      
      // If all WhatsApp attempts fail, try SMS
      if (!whatsappLaunched) {
        print('❌ All WhatsApp attempts failed, trying SMS...');
        await _sendAutomatedSMS(phone, message);
      }
    } catch (e) {
      print('❌ Error in _sendWhatsAppMessage: $e');
      await _sendAutomatedSMS(phone, message);
    }
  }

  // New method for batch messaging
  Future<void> _sendBatchMessages(List<ContactModel> contacts, String message) async {
    try {
      // Create a formatted message for all contacts
      final batchMessage = _createBatchMessage(contacts, message);
      
      // Try to use system share which allows selecting multiple recipients
      await Share.share(
        batchMessage,
        subject: '📍 Location Sharing - Multiple Contacts',
      );
      
      if (mounted) {
        CustomSnackBar.info(context, '📤 Choose WhatsApp and select multiple contacts to send');
      }
    } catch (e) {
      print('❌ Batch share failed: $e');
      
      // Fallback to individual messages with better UX
      await _sendIndividualMessagesWithConfirmation(contacts, message);
    }
  }

  String _createBatchMessage(List<ContactModel> contacts, String baseMessage) {
    final contactNames = contacts.map((c) => c.name).join(', ');
    return '''

$baseMessage

👥 Sharing with: $contactNames

''';
  }

  Future<void> _sendIndividualMessagesWithConfirmation(List<ContactModel> contacts, String message) async {
    // Show progress dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Sending Messages'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text('Sending messages to ${contacts.length} contacts...'),
            const SizedBox(height: 8),
            const Text('WhatsApp will open for each contact', 
              style: TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );

    for (int i = 0; i < contacts.length; i++) {
      final contact = contacts[i];
      final contactMessage = '$message\n\n📞 Contact: ${contact.name}';
      
      // Close dialog temporarily for WhatsApp
      Navigator.pop(context);
      
      // Send to individual contact
      await _sendWhatsAppMessage(contact.phone, contactMessage);
      
      // Show progress for remaining contacts
      if (i < contacts.length - 1) {
        await Future.delayed(const Duration(seconds: 2)); // Brief pause
        
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('Sending Messages'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text('Sent to ${i + 1}/${contacts.length} contacts'),
                const SizedBox(height: 8),
                Text('Next: ${contacts[i + 1].name}', 
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
          ),
        );
      }
    }
    
    // Close final dialog
    if (mounted) Navigator.pop(context);
    
    if (mounted) {
      CustomSnackBar.success(context, '✅ All messages sent successfully!');
    }
  }
  
  Future<void> _sendAutomatedSMS(String phone, String message) async {
    try {
      print('🔍 Trying to send automated SMS to: $phone');
      
      // Try to send SMS directly (this will still require user confirmation on Android)
      final smsUri = Uri.parse('sms:$phone?body=${Uri.encodeComponent(message)}');
      
      if (await canLaunchUrl(smsUri)) {
        await launchUrl(
          smsUri,
          mode: LaunchMode.externalApplication,
        );
        print('✅ SMS app launched with pre-filled message');
        
        if (mounted) {
          CustomSnackBar.success(context, '📱 SMS opened - just tap send!');
        }
      } else {
        print('❌ Could not launch SMS app, trying system share...');
        await _trySystemShare(message);
      }
    } catch (e) {
      print('❌ Error in _sendAutomatedSMS: $e');
      await _trySystemShare(message);
    }
  }
  
  Future<void> _trySystemShare(String message) async {
    try {
      // System share might include WhatsApp as an option
      await Share.share(
        message,
        subject: '📍 Location Sharing',
      );
      
      if (mounted) {
        CustomSnackBar.info(context, '📤 Choose WhatsApp or messaging app from the share options');
      }
    } catch (e) {
      print('❌ System share failed: $e');
      
      // Final fallback
      await Clipboard.setData(ClipboardData(text: message));
      if (mounted) {
        CustomSnackBar.info(context, '📋 Message copied - paste in WhatsApp/messaging app');
      }
    }
  }
  
  void _startLocationSharing() {
    final contactProvider = Provider.of<ContactProvider>(context, listen: false);
    final selectedContacts = contactProvider.allContacts
        .where((contact) => _selectedContactIds.contains(contact.id))
        .toList();

    if (selectedContacts.isEmpty) {
      CustomSnackBar.warning(context, 'Please select at least one contact');
      return;
    }

    if (_currentLocation == null) {
      CustomSnackBar.warning(context, 'Location not available');
      return;
    }

    // Show information dialog about the sharing process
    _showSharingInfoDialog(selectedContacts.length);
  }
  
  void _showSharingInfoDialog(int contactCount) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.info_outline, color: Colors.blue),
            SizedBox(width: 10),
            Expanded(
              child: Text('Location Sharing Info'),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Will share location with $contactCount contact(s)'),
            const SizedBox(height: 10),
            const Text('🔹 WhatsApp: Opens with message ready to send'),
           // const Text('🔹 SMS: Opens messaging app with pre-filled text'),
            const Text('🔹 One tap required to send (Android security)'),
            const SizedBox(height: 10),
            const Text('This ensures secure delivery to your contacts.'),
          ],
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
              onPressed: () {
                Navigator.pop(context);
                _proceedWithSharing();
              },
              child: const Text('Continue'),
            ),
          ),
        ],
      ),
    );
  }
  
  void _proceedWithSharing() {
    setState(() {
      _isSharingLocation = true;
      _remainingMinutes = _selectedDuration;
    });

    final contactProvider = Provider.of<ContactProvider>(context, listen: false);
    final selectedContacts = contactProvider.allContacts
        .where((contact) => _selectedContactIds.contains(contact.id))
        .toList();

    final message = '📍 *Location Sharing Started*\n\n'
        'I\'m sharing my location for $_selectedDuration minutes.\n'
        'Track me here: https://maps.google.com/?q=${_currentLocation!.latitude},${_currentLocation!.longitude}\n\n'
        'Duration: $_selectedDuration minutes\n'
        'Sent at: ${DateTime.now().toString().substring(0, 16)}';

    // Use batch messaging for better UX
    if (selectedContacts.length > 1) {
      _sendBatchMessages(selectedContacts, message);
    } else {
      // For single contact, use the original method
      _sendWhatsAppMessage(selectedContacts.first.phone, message);
    }

    // Start countdown timer (updates every minute for UI)
    _countdownTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      if (mounted && _remainingMinutes > 0) {
        setState(() {
          _remainingMinutes--;
        });
      } else {
        timer.cancel();
      }
    });

    // Start timer for periodic updates (every 5 minutes)
    _sharingTimer = Timer.periodic(const Duration(minutes: 5), (timer) {
      if (_isSharingLocation && _currentLocation != null) {
        for (var contact in selectedContacts) {
          final updateMessage = '📍 *Location Update*\n\n'
              'Current location: https://maps.google.com/?q=${_currentLocation!.latitude},${_currentLocation!.longitude}\n\n'
              'Updated at: ${DateTime.now().toString().substring(0, 16)}\n'
              'Sharing ends in: ${_selectedDuration - (timer.tick * 5)} minutes';
          
          _sendWhatsAppMessage(contact.phone, updateMessage);
        }
      }
    });

    // Auto-stop after duration
    Timer(Duration(minutes: _selectedDuration), () {
      _stopLocationSharing();
    });

    CustomSnackBar.success(context, 'Location sharing started with ${selectedContacts.length} contacts');
  }

  void _stopLocationSharing() {
    _sharingTimer?.cancel();
    _countdownTimer?.cancel();
    setState(() {
      _isSharingLocation = false;
      _remainingMinutes = 0;
    });

    final contactProvider = Provider.of<ContactProvider>(context, listen: false);
    final selectedContacts = contactProvider.allContacts
        .where((contact) => _selectedContactIds.contains(contact.id))
        .toList();

    for (var contact in selectedContacts) {
      final stopMessage = '🛑 *Location Sharing Stopped*\n\n'
          'My location sharing has ended.\n'
          'Last location: https://maps.google.com/?q=${_currentLocation?.latitude ?? 0},${_currentLocation?.longitude ?? 0}\n\n'
          'Stopped at: ${DateTime.now().toString().substring(0, 16)}';
      
      _sendWhatsAppMessage(contact.phone, stopMessage);
    }

    CustomSnackBar.info(context, 'Location sharing stopped - notifications sent');
  }

  @override
  Widget build(BuildContext context) {
    return NoBackGesture(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Share Location'),
          leading: Builder(
          builder: (context) => IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () {
              Navigator.of(context).pop(); // This will work
            },
          ),
        ),
        ),
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Current Location Card
                Card(
                  elevation: 3,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2196F3), Color(0xFF1976D2)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.my_location,
                          size: 50,
                          color: Colors.white,
                        ),
                        const SizedBox(height: 15),
                        const Text(
                          'Your Current Location',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _currentAddress,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 14,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 5),
                        const Text(
                          'Lat: 40.7128° N, Long: 74.0060° W',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 15),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            SizedBox(
                              width: MediaQuery.of(context).size.width * 0.3,
                              child: ElevatedButton.icon(
                                onPressed: () {
                                  if (_currentLocation != null) {
                                    final locationLink = 'https://maps.google.com/?q=${_currentLocation!.latitude},${_currentLocation!.longitude}';
                                    Clipboard.setData(
                                      ClipboardData(text: locationLink),
                                    );
                                    CustomSnackBar.success(context, 'Location link copied!');
                                  } else {
                                    CustomSnackBar.error(context, 'Location not available');
                                  }
                                },
                                icon: const Icon(Icons.copy),
                                label: const Text('Copy Link'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF2196F3),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: MediaQuery.of(context).size.width * 0.3,
                              child: ElevatedButton.icon(
                                onPressed: _getCurrentLocation,
                                icon: const Icon(Icons.refresh),
                                label: const Text('Refresh'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.white,
                                  foregroundColor: const Color(0xFF2196F3),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
      
                const SizedBox(height: 30),
      
                // Share Duration
                const Text(
                  'Share Duration',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
                Wrap(
                  spacing: 10,
                  children: [
                    _buildDurationChip(15),
                    _buildDurationChip(30),
                    _buildDurationChip(60),
                    _buildDurationChip(120),
                  ],
                ),
      
                const SizedBox(height: 30),
      
                // Select Contacts
                const Text(
                  'Select Contacts to Share With',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 15),
      
                // Emergency Contacts Section
                Consumer<ContactProvider>(
                  builder: (context, contactProvider, child) {
                    final emergencyContacts = contactProvider.emergencyContacts;
                    
                    if (emergencyContacts.isEmpty) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.orange.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.warning_amber, color: Colors.orange),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'No emergency contacts found. Add emergency contacts for quick access in emergencies.',
                                style: TextStyle(color: Colors.orange),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
      
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.emergency, color: Colors.red),
                            const SizedBox(width: 8),
                            const Text(
                              'Emergency Contacts',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: emergencyContacts.length,
                          itemBuilder: (context, index) {
                            final contact = emergencyContacts[index];
                            final isSelected = _selectedContactIds.contains(contact.id ?? '');
                            
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: CheckboxListTile(
                                value: isSelected,
                                onChanged: (value) {
                                  setState(() {
                                    if (value == true) {
                                      _selectedContactIds.add(contact.id ?? '');
                                    } else {
                                      _selectedContactIds.remove(contact.id ?? '');
                                    }
                                  });
                                },
                                title: Text(contact.name),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(contact.phone),
                                    if (contact.service != null)
                                      Text(
                                        'Service: ${contact.service}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                  ],
                                ),
                                secondary: CircleAvatar(
                                  backgroundColor: Colors.red.withValues(alpha: 0.1),
                                  child: const Icon(Icons.emergency, color: Colors.red),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
      
                const SizedBox(height: 20),
      
                // Personal Contacts Section
                Consumer<ContactProvider>(
                  builder: (context, contactProvider, child) {
                    final personalContacts = contactProvider.personalContacts;
                    
                    if (personalContacts.isEmpty) {
                      return Container(
                        margin: const EdgeInsets.only(bottom: 20),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Colors.blue.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.info_outline, color: Colors.blue),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Text(
                                'No personal contacts found. Add personal contacts to share your location with family and friends.',
                                style: TextStyle(color: Colors.blue),
                              ),
                            ),
                          ],
                        ),
                      );
                    }
      
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.people, color: Colors.blue),
                            const SizedBox(width: 8),
                            const Text(
                              'Personal Contacts',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: personalContacts.length,
                          itemBuilder: (context, index) {
                            final contact = personalContacts[index];
                            final isSelected = _selectedContactIds.contains(contact.id ?? '');
                            
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: CheckboxListTile(
                                value: isSelected,
                                onChanged: (value) {
                                  setState(() {
                                    if (value == true) {
                                      _selectedContactIds.add(contact.id ?? '');
                                    } else {
                                      _selectedContactIds.remove(contact.id ?? '');
                                    }
                                  });
                                },
                                title: Text(contact.name),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(contact.phone),
                                    if (contact.relation != null)
                                      Text(
                                        'Relation: ${contact.relation}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey[600],
                                        ),
                                      ),
                                  ],
                                ),
                                secondary: CircleAvatar(
                                  backgroundColor: Colors.blue.withValues(alpha: 0.1),
                                  child: const Icon(Icons.person, color: Colors.blue),
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    );
                  },
                ),
      
                const SizedBox(height: 30),
      
                // Share Button
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (_isSharingLocation) {
                        _stopLocationSharing();
                      } else {
                        _startLocationSharing();
                      }
                    },
                    icon: Icon(
                        _isSharingLocation ? Icons.stop : Icons.share_location),
                    label: Text(
                      _isSharingLocation ? 'Stop Sharing' : 'Start Sharing',
                      style: const TextStyle(fontSize: 18),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isSharingLocation
                          ? Colors.orange
                          : const Color(0xFF2196F3),
                    ),
                  ),
                ),
      
                if (_isSharingLocation) ...[
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(15),
                    decoration: BoxDecoration(
                      color: Colors.green.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.green),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.check_circle, color: Colors.green),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Your location is being shared in real-time',
                                style: TextStyle(color: Colors.green),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Icon(Icons.timer, color: Colors.green, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Time remaining: $_remainingMinutes minutes',
                              style: const TextStyle(
                                color: Colors.green,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        LinearProgressIndicator(
                          value: (_selectedDuration - _remainingMinutes) / _selectedDuration,
                          backgroundColor: Colors.green.withValues(alpha: 0.2),
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDurationChip(int minutes) {
    final isSelected = _selectedDuration == minutes;
    return ChoiceChip(
      label: Text('$minutes min'),
      selected: isSelected,
      onSelected: (selected) {
        setState(() {
          _selectedDuration = minutes;
        });
      },
      selectedColor: const Color(0xFF2196F3),
      labelStyle: TextStyle(
        color: isSelected ? Colors.white : Colors.black,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
    );
  }
}
