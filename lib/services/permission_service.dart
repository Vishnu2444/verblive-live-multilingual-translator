import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'overlay_service.dart';

class PermissionStatusReport {
  final bool overlayGranted;
  final bool microphoneGranted;
  final bool notificationGranted;
  final bool batteryOptimizationIgnored;

  const PermissionStatusReport({
    required this.overlayGranted,
    required this.microphoneGranted,
    required this.notificationGranted,
    required this.batteryOptimizationIgnored,
  });

  bool get areCorePermissionsGranted => overlayGranted && microphoneGranted;
  bool get allGranted => overlayGranted && microphoneGranted;
}

/// Service managing all system permissions required by LiveLingo
class PermissionService {
  static const String _keyOnboardingCompleted = 'has_completed_onboarding';
  static const String _keyBackgroundRequested = 'has_requested_background_perm';
  final OverlayService _overlayService = OverlayService();

  /// Check all permission statuses at once
  Future<PermissionStatusReport> checkAllPermissions() async {
    if (kIsWeb) {
      return const PermissionStatusReport(
        overlayGranted: true,
        microphoneGranted: true,
        notificationGranted: true,
        batteryOptimizationIgnored: true,
      );
    }

    final prefs = await SharedPreferences.getInstance();
    final hasRequestedBg = prefs.getBool(_keyBackgroundRequested) ?? false;

    // Overlay check
    bool overlay = false;
    try {
      overlay = await _overlayService.hasOverlayPermission();
      if (!overlay) {
        overlay = await Permission.systemAlertWindow.isGranted;
      }
    } catch (_) {
      overlay = false;
    }

    // Microphone check
    bool mic = false;
    try {
      mic = await Permission.microphone.isGranted;
    } catch (_) {
      mic = false;
    }

    // Notification check
    bool notification = false;
    try {
      notification = await Permission.notification.isGranted;
    } catch (_) {
      notification = true;
    }

    // Battery optimization check
    bool battery = false;
    try {
      battery = await Permission.ignoreBatteryOptimizations.isGranted;
    } catch (_) {
      battery = false;
    }

    return PermissionStatusReport(
      overlayGranted: overlay,
      microphoneGranted: mic,
      notificationGranted: notification || hasRequestedBg,
      batteryOptimizationIgnored: battery || hasRequestedBg,
    );
  }

  /// Request overlay (Display Over Other Apps) permission
  Future<bool> requestOverlayPermission() async {
    if (kIsWeb) return true;
    try {
      final nativeResult = await _overlayService.requestOverlayPermission();
      if (nativeResult) return true;
      final status = await Permission.systemAlertWindow.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Request Microphone permission
  Future<bool> requestMicrophonePermission() async {
    if (kIsWeb) return true;
    try {
      final status = await Permission.microphone.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Request Notification permission (Android 13+)
  Future<bool> requestNotificationPermission() async {
    if (kIsWeb) return true;
    try {
      final status = await Permission.notification.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Request Ignore Battery Optimizations permission
  Future<bool> requestBatteryOptimization() async {
    if (kIsWeb) return true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyBackgroundRequested, true);
      final status = await Permission.ignoreBatteryOptimizations.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Open application settings page
  Future<bool> openSettings() async {
    return await openAppSettings();
  }

  /// Sequentially request all needed permissions in an onboarding wizard flow
  Future<PermissionStatusReport> requestAllPermissionsSequentially({
    Function(String stepName)? onStepStarted,
  }) async {
    if (kIsWeb) {
      return const PermissionStatusReport(
        overlayGranted: true,
        microphoneGranted: true,
        notificationGranted: true,
        batteryOptimizationIgnored: true,
      );
    }

    // 1. Microphone
    onStepStarted?.call('Microphone Access');
    final micStatus = await Permission.microphone.status;
    if (!micStatus.isGranted) {
      await Permission.microphone.request();
    }

    // 2. Notifications
    onStepStarted?.call('Notifications');
    final notifStatus = await Permission.notification.status;
    if (!notifStatus.isGranted) {
      await Permission.notification.request();
    }

    // 3. Overlay (Display Over Other Apps)
    onStepStarted?.call('Overlay Window');
    final hasOverlay = await _overlayService.hasOverlayPermission();
    if (!hasOverlay) {
      await _overlayService.requestOverlayPermission();
    }

    // 4. Battery Optimization
    onStepStarted?.call('Background Execution');
    final batteryStatus = await Permission.ignoreBatteryOptimizations.status;
    if (!batteryStatus.isGranted) {
      await Permission.ignoreBatteryOptimizations.request();
    }

    return await checkAllPermissions();
  }

  /// Check whether user has completed onboarding previously
  Future<bool> isOnboardingCompleted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_keyOnboardingCompleted) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Mark onboarding as completed
  Future<void> setOnboardingCompleted(bool completed) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_keyOnboardingCompleted, completed);
    } catch (_) {
      // Ignore
    }
  }

  /// Reset onboarding flag (for testing or re-onboarding)
  Future<void> resetOnboarding() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_keyOnboardingCompleted);
    } catch (_) {
      // Ignore
    }
  }
}

