import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

// =====================================
// NOTIFICATION SERVICE
// =====================================

class NotificationService {

  static final NotificationService _instance =
      NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  // ===================================
  // INIT
  // ===================================

  Future<void> init() async {

    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/launcher_icon');

    const initSettings =
        InitializationSettings(android: androidSettings);

    await _plugin.initialize(initSettings);

    // Tạo channel cho Android 8.0+
    const gasChannel = AndroidNotificationChannel(
      'gas_alert',
      'Cảnh báo khí gas',
      description: 'Thông báo khi phát hiện khí gas nguy hiểm',
      importance: Importance.max,
      enableVibration: true,
      playSound: true,
    );

    const motionChannel = AndroidNotificationChannel(
      'motion_alert',
      'Cảnh báo chuyển động',
      description: 'Thông báo khi phát hiện chuyển động trong nhà',
      importance: Importance.high,
      enableVibration: true,
    );

    final androidPlugin =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(gasChannel);
    await androidPlugin?.createNotificationChannel(motionChannel);

    // Yêu cầu quyền thông báo (Android 13+) nhưng không await để tránh treo splash screen
    androidPlugin?.requestNotificationsPermission();

    _initialized = true;
  }

  // ===================================
  // GAS ALERT
  // ===================================

  Future<void> showGasAlert() async {

    const androidDetails = AndroidNotificationDetails(
      'gas_alert',
      'Cảnh báo khí gas',
      channelDescription: 'Thông báo khi phát hiện khí gas nguy hiểm',
      importance: Importance.max,
      priority: Priority.high,
      color: Color(0xFFFF6B6B),
      enableVibration: true,
      playSound: true,
      styleInformation: BigTextStyleInformation(
        'Mức khí gas vượt ngưỡng an toàn. Kiểm tra nhà bếp ngay và mở cửa thông thoáng!',
      ),
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      1,
      '⚠️ Cảnh báo rò rỉ khí gas!',
      'Mức khí gas vượt ngưỡng an toàn. Kiểm tra nhà bếp ngay!',
      details,
    );
  }

  Future<void> cancelGasAlert() async {
    await _plugin.cancel(1);
  }

  // ===================================
  // MOTION ALERT
  // ===================================

  Future<void> showMotionAlert() async {

    const androidDetails = AndroidNotificationDetails(
      'motion_alert',
      'Cảnh báo chuyển động',
      channelDescription: 'Thông báo khi phát hiện chuyển động trong nhà',
      importance: Importance.high,
      priority: Priority.high,
      enableVibration: true,
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(
      2,
      '🚨 Phát hiện chuyển động!',
      'Có người trong phòng khách. Đèn đã tự động bật.',
      details,
    );
  }
}
