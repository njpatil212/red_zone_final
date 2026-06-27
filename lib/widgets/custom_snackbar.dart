import 'package:flutter/material.dart';

enum SnackBarType {
  success,
  error,
  warning,
  info,
}

class CustomSnackBar {
  static void show(
    BuildContext context, {
    required String message,
    required SnackBarType type,
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
  }) {
    Color backgroundColor;
    IconData defaultIcon;

    switch (type) {
      case SnackBarType.success:
        backgroundColor = Colors.green;
        defaultIcon = Icons.check_circle_outline_rounded;
        break;
      case SnackBarType.error:
        backgroundColor = Colors.red;
        defaultIcon = Icons.error_outline_rounded;
        break;
      case SnackBarType.warning:
        backgroundColor = Colors.orange;
        defaultIcon = Icons.warning_amber_rounded;
        break;
      case SnackBarType.info:
        backgroundColor = Colors.blue;
        defaultIcon = Icons.info_outline_rounded;
        break;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: duration,
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
        ),
        content: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon ?? defaultIcon,
              color: Colors.white,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Convenience methods for common types
  static void success(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
  }) {
    show(
      context,
      message: message,
      type: SnackBarType.success,
      duration: duration,
      icon: icon,
    );
  }

  static void error(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
  }) {
    show(
      context,
      message: message,
      type: SnackBarType.error,
      duration: duration,
      icon: icon,
    );
  }

  static void warning(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
  }) {
    show(
      context,
      message: message,
      type: SnackBarType.warning,
      duration: duration,
      icon: icon,
    );
  }

  static void info(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    IconData? icon,
  }) {
    show(
      context,
      message: message,
      type: SnackBarType.info,
      duration: duration,
      icon: icon,
    );
  }
}
