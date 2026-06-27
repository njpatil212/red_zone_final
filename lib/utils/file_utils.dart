import 'dart:io';
import 'package:flutter/foundation.dart';

/// Utility class for handling file operations and URI parsing
class FileUtils {
  /// Safely creates a File object from a file path or URI
  /// Handles both file:// URIs and absolute file paths
  /// 
  /// [filePath] can be:
  /// - A file:// URI (e.g., "file:///path/to/file.jpg")
  /// - An absolute file path (e.g., "/path/to/file.jpg")
  /// - A relative file path (e.g., "path/to/file.jpg")
  /// 
  /// Returns a File object. If the input is invalid, returns an empty File
  /// to prevent crashes.
  static File getValidFile(String filePath) {
    try {
      if (filePath.isEmpty) {
        return File('');
      }

      // Clean up the file path - remove any invalid characters or extra data
      String cleanedPath = _cleanFilePath(filePath);

      if (cleanedPath.startsWith('file://')) {
        // Handle file:// URI scheme
        try {
          final uri = Uri.parse(cleanedPath);
          return File(uri.path);
        } catch (e) {
          // If URI parsing fails, try to extract the path manually
          if (kDebugMode) {
            print('URI parsing failed for: $cleanedPath, error: $e');
          }
          // Remove file:// prefix and use the rest as path
          final path = cleanedPath.replaceFirst('file://', '');
          return File(path);
        }
      } else if (cleanedPath.startsWith('http://') || cleanedPath.startsWith('https://')) {
        // This is a network URL, not a local file
        if (kDebugMode) {
          print('Warning: getValidFile called with network URL: $cleanedPath');
        }
        return File('');
      } else {
        // Handle absolute or relative file paths
        return File(cleanedPath);
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error creating File from path: $filePath, error: $e');
      }
      // Return a dummy file to prevent crashes
      return File('');
    }
  }

  /// Cleans a file path by removing invalid characters and extra data
  /// 
  /// [filePath] The file path to clean
  /// Returns a cleaned file path
  static String _cleanFilePath(String filePath) {
    try {
      // Remove any query parameters or fragments
      String cleaned = filePath.split('?').first.split('#').first;
      
      // For file:// URIs, validate the structure
      if (cleaned.startsWith('file://')) {
        // Ensure the URI is properly formatted
        final uri = Uri.parse(cleaned);
        if (uri.path.isEmpty) {
          // If path is empty, this is invalid
          return '';
        }
        // Reconstruct the URI to ensure it's valid
        cleaned = 'file://${uri.path}';
      }
      
      // Remove any trailing whitespace
      cleaned = cleaned.trim();
      
      return cleaned;
    } catch (e) {
      if (kDebugMode) {
        print('Error cleaning file path: $filePath, error: $e');
      }
      // Return original path if cleaning fails
      return filePath;
    }
  }

  /// Checks if a path is a local file path
  /// Returns true for local files, false for network URLs
  /// 
  /// [path] can be a file:// URI, absolute path, or network URL
  static bool isLocalPath(String path) {
    try {
      if (path.isEmpty) return false;
      
      // Clean the path first
      final cleanedPath = _cleanFilePath(path);
      
      if (cleanedPath.startsWith('file://')) {
        // Handle file:// URI scheme
        try {
          final file = File(Uri.parse(cleanedPath).path);
          return file.existsSync();
        } catch (e) {
          // If URI parsing fails, try manual extraction
          if (kDebugMode) {
            print('URI parsing failed in isLocalPath for: $cleanedPath, error: $e');
          }
          final filePath = cleanedPath.replaceFirst('file://', '');
          return File(filePath).existsSync();
        }
      } else {
        // Handle absolute path without scheme or network URLs
        return !cleanedPath.startsWith('http') && File(cleanedPath).existsSync();
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error checking if path is local: $path, error: $e');
      }
      return false;
    }
  }

  /// Checks if a file exists and is accessible
  /// 
  /// [file] The File object to check
  /// Returns true if the file exists and is accessible
  static bool fileExists(File file) {
    try {
      return file.existsSync();
    } catch (e) {
      if (kDebugMode) {
        print('Error checking file existence: ${file.path}, error: $e');
      }
      return false;
    }
  }

  /// Gets the file extension from a file path or URL
  /// 
  /// [path] The file path or URL
  /// Returns the file extension (including the dot) or empty string if not found
  static String getFileExtension(String path) {
    try {
      final uri = Uri.parse(path);
      String fileName = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : path;
      
      // Handle query parameters in URLs
      if (fileName.contains('?')) {
        fileName = fileName.split('?').first;
      }
      
      final lastDotIndex = fileName.lastIndexOf('.');
      return lastDotIndex != -1 ? fileName.substring(lastDotIndex) : '';
    } catch (e) {
      if (kDebugMode) {
        print('Error getting file extension from path: $path, error: $e');
      }
      return '';
    }
  }

  /// Checks if a file is an image based on its extension
  /// 
  /// [path] The file path or URL
  /// Returns true if the file appears to be an image
  static bool isImageFile(String path) {
    final extension = getFileExtension(path).toLowerCase();
    const imageExtensions = [
      '.jpg', '.jpeg', '.png', '.gif', '.bmp', '.webp', '.svg',
      '.heic', '.heif'  // Apple formats
    ];
    return imageExtensions.contains(extension);
  }

  /// Checks if a file is a video based on its extension
  /// 
  /// [path] The file path or URL
  /// Returns true if the file appears to be a video
  static bool isVideoFile(String path) {
    final extension = getFileExtension(path).toLowerCase();
    const videoExtensions = [
      '.mp4', '.avi', '.mov', '.mkv', '.wmv', '.flv', '.webm',
      '.m4v', '.3gp'  // Common mobile formats
    ];
    return videoExtensions.contains(extension);
  }
}
