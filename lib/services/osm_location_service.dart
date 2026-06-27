import 'dart:convert';
import 'package:http/http.dart' as http;

class OSMLocationSuggestion {
  final String displayName;
  final double lat;
  final double lon;

  OSMLocationSuggestion({
    required this.displayName,
    required this.lat,
    required this.lon,
  });

  factory OSMLocationSuggestion.fromJson(Map<String, dynamic> json) {
    return OSMLocationSuggestion(
      displayName: json['display_name'],
      lat: double.parse(json['lat']),
      lon: double.parse(json['lon']),
    );
  }
}

class OSMLocationService {
  static DateTime? _lastApiCall;
  static int _retryCount = 0;
  static const Duration _minApiInterval = Duration(seconds: 2);
  static const int _maxRetries = 3;

  static Future<List<OSMLocationSuggestion>> searchLocation(
      String query) async {
    try {
      // Rate limiting: ensure minimum interval between API calls
      final now = DateTime.now();
      if (_lastApiCall != null) {
        final timeSinceLastCall = now.difference(_lastApiCall!);
        if (timeSinceLastCall < _minApiInterval) {
          final waitTime = _minApiInterval - timeSinceLastCall;
          print('🌐 OSM Service: Rate limiting - waiting ${waitTime.inMilliseconds}ms');
          await Future.delayed(waitTime);
        }
      }
      _lastApiCall = DateTime.now();

      final url =
          "https://nominatim.openstreetmap.org/search?"
          "q=$query, Pune, Maharashtra, India"
          "&format=json"
          "&addressdetails=1"
          "&limit=5";

      print('🌐 OSM Service: Searching for: "$query" (Attempt ${_retryCount + 1})');
      print('🌐 OSM Service: URL: $url');

      final response = await http.get(
        Uri.parse(url),
        headers: {
          // Required by Nominatim usage policy
          'User-Agent': 'SafeZoneApp/1.0 (contact@safezone.com)',
        },
      );

      print('🌐 OSM Service: Status code: ${response.statusCode}');

      if (response.statusCode == 200) {
        final List data = json.decode(response.body);
        print('🌐 OSM Service: Found ${data.length} results');
        _retryCount = 0; // Reset retry count on success

        return data
            .map((json) => OSMLocationSuggestion.fromJson(json))
            .toList();
      } else if (response.statusCode == 429) {
        print('❌ OSM Service: Rate limited (429)');
        _retryCount++;
        
        if (_retryCount < _maxRetries) {
          // Exponential backoff: 2s, 4s, 8s
          final backoffTime = Duration(seconds: 2 * _retryCount);
          print('🌐 OSM Service: Retrying in ${backoffTime.inSeconds}s...');
          await Future.delayed(backoffTime);
          return await searchLocation(query); // Retry
        } else {
          print('❌ OSM Service: Max retries reached - providing fallback');
          _retryCount = 0;
          // Return fallback Pune locations when completely rate limited
          return _getFallbackPuneLocations(query);
        }
      } else {
        print('❌ OSM Service: Failed with status ${response.statusCode}');
        print('❌ OSM Service: Response body: ${response.body}');
        _retryCount = 0;
        throw Exception("Failed to fetch locations (Status: ${response.statusCode})");
      }
    } catch (e) {
      print('❌ OSM Service: Exception: $e');
      _retryCount = 0;
      throw Exception("Failed to fetch locations: $e");
    }
  }

  static List<OSMLocationSuggestion> _getFallbackPuneLocations(String query) {
    print('🌐 OSM Service: Providing fallback Pune locations for: "$query"');
    
    // Major Pune locations with coordinates for crime reporting
    final fallbackLocations = [
      OSMLocationSuggestion(
        displayName: 'Shaniwar Wada, Pune, Maharashtra, India',
        lat: 18.5195,
        lon: 73.8553,
      ),
      OSMLocationSuggestion(
        displayName: 'Pune Railway Station, Pune, Maharashtra, India',
        lat: 18.5294,
        lon: 73.8565,
      ),
      OSMLocationSuggestion(
        displayName: 'FC Road, Pune, Maharashtra, India',
        lat: 18.5314,
        lon: 73.8446,
      ),
      OSMLocationSuggestion(
        displayName: 'JM Road, Pune, Maharashtra, India',
        lat: 18.5167,
        lon: 73.8562,
      ),
      OSMLocationSuggestion(
        displayName: 'Koregaon Park, Pune, Maharashtra, India',
        lat: 18.5355,
        lon: 73.8926,
      ),
      OSMLocationSuggestion(
        displayName: 'Kalyani Nagar, Pune, Maharashtra, India',
        lat: 18.5416,
        lon: 73.9027,
      ),
      OSMLocationSuggestion(
        displayName: 'Viman Nagar, Pune, Maharashtra, India',
        lat: 18.5665,
        lon: 73.9145,
      ),
      OSMLocationSuggestion(
        displayName: 'Hinjewadi, Pune, Maharashtra, India',
        lat: 18.5975,
        lon: 73.7358,
      ),
      OSMLocationSuggestion(
        displayName: 'Magarpatta City, Pune, Maharashtra, India',
        lat: 18.5119,
        lon: 74.0043,
      ),
      OSMLocationSuggestion(
        displayName: 'Aundh, Pune, Maharashtra, India',
        lat: 18.5621,
        lon: 73.8087,
      ),
      OSMLocationSuggestion(
        displayName: 'Baner, Pune, Maharashtra, India',
        lat: 18.5655,
        lon: 73.7759,
      ),
      OSMLocationSuggestion(
        displayName: 'Kothrud, Pune, Maharashtra, India',
        lat: 18.5061,
        lon: 73.8037,
      ),
      OSMLocationSuggestion(
        displayName: 'Deccan Gymkhana, Pune, Maharashtra, India',
        lat: 18.5174,
        lon: 73.8479,
      ),
      OSMLocationSuggestion(
        displayName: 'Camp Area, Pune, Maharashtra, India',
        lat: 18.5146,
        lon: 73.8779,
      ),
      OSMLocationSuggestion(
        displayName: 'Shivajinagar, Pune, Maharashtra, India',
        lat: 18.5296,
        lon: 73.8685,
      ),
    ];

    // Try to match query with fallback locations
    final queryLower = query.toLowerCase();
    final matchingLocations = fallbackLocations.where((location) {
      return location.displayName.toLowerCase().contains(queryLower);
    }).take(5).toList();

    print('🌐 OSM Service: Returning ${matchingLocations.length} fallback locations');
    return matchingLocations;
  }
}
