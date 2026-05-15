import 'package:flutter/material.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:async';
import 'manage_users_page.dart';
import '../app_state.dart';
import '../app_theme.dart';
import '../widgets/sensor_card.dart';
import '../widgets/device_card.dart';
import '../services/notification_service.dart';

class SmartHomePage extends StatefulWidget {
  const SmartHomePage({super.key});
  @override
  State<SmartHomePage> createState() => _SmartHomePageState();
}

class _SmartHomePageState extends State<SmartHomePage> with TickerProviderStateMixin {
  late MqttServerClient client;
  String connectionStatus = "Ngắt kết nối";
  bool gateOpen = false;
  bool gasAlert = false;
  bool buzzerMuted = false;
  bool _prevGasAlert = false;
  bool _prevMotion = false;
  bool isDarkMode = true;
  late TabController _tabController;

  // --- Đèn ngoài trời: chế độ thủ công ---
  bool _outdoorManualMode = false; // false = tự động (LDR), true = thủ công
  bool _outdoorManualOn = false;   // trạng thái bật/tắt thủ công

  // --- Cổng: chế độ tự động HC-SR04 ---
  bool _gateAutoDetectEnabled = true; // true = auto, false = manual only

  // --- Đèn phòng khách: cấu hình giờ ban đêm cho PIR ---
  bool _livingroomNightModeEnabled = false;
  TimeOfDay _livingroomNightStart = const TimeOfDay(hour: 20, minute: 0);
  TimeOfDay _livingroomNightEnd = const TimeOfDay(hour: 6, minute: 0);
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  late AnimationController _motionController;
  late Animation<double> _motionAnimation;
  final _notif = NotificationService();

  bool _isLoadingAuth = true;
  bool _hasAccess = false;
  String _userRole = '';

  Timer? _scheduleTimer;
  Timer? _sensorLogTimer;
  final Map<String, TimeOfDay?> _turnOnTimes = {};
  final Map<String, TimeOfDay?> _turnOffTimes = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _pulseController = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.9, end: 1.1).animate(CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut));
    _motionController = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _motionAnimation = Tween<double>(begin: 0, end: -8).animate(CurvedAnimation(parent: _motionController, curve: Curves.easeInOut));
    _checkAccessAndSetup();
    _scheduleTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkSchedules());
    // Ghi lịch sử cảm biến mỗi 5 phút
    _sensorLogTimer = Timer.periodic(const Duration(minutes: 5), (_) => _logSensorData());
  }

  Future<void> _checkAccessAndSetup() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    
    final email = user.email!;
    
    try {
      final docRef = FirebaseFirestore.instance.collection('homes').doc('my_home');
      
      // Lắng nghe sự thay đổi quyền real-time
      docRef.snapshots().listen((doc) async {
        if (!doc.exists) {
          // Người đầu tiên đăng nhập sẽ tự động thành Admin
          await docRef.set({
            'adminEmail': email,
            'sharedWithEmails': [],
          });
          if (mounted) {
            setState(() { _hasAccess = true; _userRole = 'admin'; _isLoadingAuth = false; });
            setupMqtt();
            _loadSettings();
          }
        } else {
          final data = doc.data()!;
          final adminEmail = data['adminEmail'] as String;
          final sharedWith = List<String>.from(data['sharedWithEmails'] ?? []);
          
          if (!mounted) return;

          if (email == adminEmail) {
            if (!_hasAccess) { setupMqtt(); _loadSettings(); }
            setState(() { _hasAccess = true; _userRole = 'admin'; _isLoadingAuth = false; });
          } else if (sharedWith.contains(email)) {
            if (!_hasAccess) { setupMqtt(); _loadSettings(); }
            setState(() { _hasAccess = true; _userRole = 'user'; _isLoadingAuth = false; });
          } else {
            if (_hasAccess) client.disconnect();
            setState(() { _hasAccess = false; _isLoadingAuth = false; });
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _isLoadingAuth = false);
    }
  }

  // ===== LOAD CÀI ĐẶT TỪ FIRESTORE =====
  Future<void> _loadSettings() async {
    try {
      final doc = await FirebaseFirestore.instance.collection('homes').doc('my_home').get();
      if (!doc.exists || !mounted) return;
      final data = doc.data()!;

      setState(() {
        // Giao diện
        isDarkMode = data['darkMode'] as bool? ?? true;

        // Đèn ngoài trời
        _outdoorManualMode = data['outdoorManualMode'] as bool? ?? false;
        _outdoorManualOn   = data['outdoorManualOn']   as bool? ?? false;

        // Cổng
        _gateAutoDetectEnabled = data['gateAutoDetectEnabled'] as bool? ?? true;

        // Chế độ ban đêm phòng khách
        _livingroomNightModeEnabled = data['livingroomNightModeEnabled'] as bool? ?? false;
        final nightStartStr = data['livingroomNightStart'] as String?;
        final nightEndStr   = data['livingroomNightEnd']   as String?;
        if (nightStartStr != null) {
          final parts = nightStartStr.split(':');
          _livingroomNightStart = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
        }
        if (nightEndStr != null) {
          final parts = nightEndStr.split(':');
          _livingroomNightEnd = TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1]));
        }

        // Hẹn giờ thiết bị
        final schedulesData = data['schedules'] as Map<String, dynamic>?;
        if (schedulesData != null) {
          schedulesData.forEach((topic, times) {
            if (times is Map) {
              final onStr  = times['on']  as String?;
              final offStr = times['off'] as String?;
              if (onStr != null) {
                final p = onStr.split(':');
                _turnOnTimes[topic] = TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
              }
              if (offStr != null) {
                final p = offStr.split(':');
                _turnOffTimes[topic] = TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
              }
            }
          });
        }
      });
    } catch (e) {
      // Bỏ qua lỗi load, dùng giá trị mặc định
    }
  }

  // ===== LƯU CÀI ĐẶT LÊN FIRESTORE =====
  Future<void> _saveSettings() async {
    try {
      // Xây dựng map hẹn giờ
      final Map<String, dynamic> schedulesMap = {};
      final allTopics = <String>{..._turnOnTimes.keys, ..._turnOffTimes.keys};
      for (final topic in allTopics) {
        final on  = _turnOnTimes[topic];
        final off = _turnOffTimes[topic];
        schedulesMap[topic.replaceAll('/', '_')] = {
          if (on  != null) 'on':  '${on.hour.toString().padLeft(2,'0')}:${on.minute.toString().padLeft(2,'0')}',
          if (off != null) 'off': '${off.hour.toString().padLeft(2,'0')}:${off.minute.toString().padLeft(2,'0')}',
        };
      }

      await FirebaseFirestore.instance.collection('homes').doc('my_home').set({
        // Giao diện
        'darkMode': isDarkMode,

        // Đèn ngoài trời
        'outdoorManualMode': _outdoorManualMode,
        'outdoorManualOn':   _outdoorManualOn,

        // Cổng
        'gateAutoDetectEnabled': _gateAutoDetectEnabled,

        // Chế độ ban đêm phòng khách
        'livingroomNightModeEnabled': _livingroomNightModeEnabled,
        'livingroomNightStart': '${_livingroomNightStart.hour.toString().padLeft(2,'0')}:${_livingroomNightStart.minute.toString().padLeft(2,'0')}',
        'livingroomNightEnd':   '${_livingroomNightEnd.hour.toString().padLeft(2,'0')}:${_livingroomNightEnd.minute.toString().padLeft(2,'0')}',

        // Hẹn giờ
        'schedules': schedulesMap,
      }, SetOptions(merge: true)); // merge=true: chỉ cập nhật các trường này, không xóa trường cũ
    } catch (e) {
      // Bỏ qua lỗi save
    }
  }

  // ===== NHÓM 3: GHI LỊCH SỬ CẢM BIẾN =====
  Future<void> _logSensorData() async {
    if (!_hasAccess || !isConnected) return;
    try {
      await FirebaseFirestore.instance
          .collection('homes').doc('my_home')
          .collection('sensorLogs')
          .add({
        'timestamp':   FieldValue.serverTimestamp(),
        'temperature': temperature,
        'humidity':    humidity,
        'gasValue':    gasValue,
        'lightValue':  lightValue,
        'distance':    distance,
        'motionDetected': motionDetected,
      });
    } catch (_) {}
  }

  // ===== NHÓM 4: GHI LỊCH SỬ CẢNH BÁO =====
  Future<void> _logAlert(String type, String detail) async {
    if (!_hasAccess) return;
    try {
      await FirebaseFirestore.instance
          .collection('homes').doc('my_home')
          .collection('alertLogs')
          .add({
        'type':      type,
        'detail':    detail,
        'timestamp': FieldValue.serverTimestamp(),
        'resolved':  false,
      });
    } catch (_) {}
  }

  // ===== NHÓM 5: GHI NHẬT KÝ THAO TÁC NGƯỜI DÙNG =====
  Future<void> _logActivity(String action, {String? device, String? value}) async {
    if (!_hasAccess) return;
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('homes').doc('my_home')
          .collection('activityLogs')
          .add({
        'userEmail': user.email ?? 'Không rõ',
        'userRole':  _userRole,
        'action':    action,
        if (device != null) 'device': device,
        if (value  != null) 'value':  value,
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _scheduleTimer?.cancel();
    _sensorLogTimer?.cancel();
    client.disconnect();
    _tabController.dispose();
    _pulseController.dispose();
    _motionController.dispose();
    super.dispose();
  }

  Future<void> setupMqtt() async {
    client = MqttServerClient('broker.hivemq.com', 'flutter_smarthome_${DateTime.now().millisecondsSinceEpoch}');
    client.port = 1883;
    client.keepAlivePeriod = 60;
    client.autoReconnect = true;
    client.onConnected = onConnected;
    client.onDisconnected = onDisconnected;
    client.logging(on: false);
    try {
      await client.connect();
      client.updates?.listen((List<MqttReceivedMessage<MqttMessage>> msgs) {
        final msg = msgs[0].payload as MqttPublishMessage;
        final topic = msgs[0].topic;
        final payload = MqttPublishPayload.bytesToStringAsString(msg.payload.message);
        setState(() {
          if (topic == 'smarthome/bedroom/temperature') temperature = double.tryParse(payload) ?? 0;
          else if (topic == 'smarthome/bedroom/humidity') humidity = double.tryParse(payload) ?? 0;
          else if (topic == 'smarthome/bedroom/lightlevel') lightValue = double.tryParse(payload) ?? 0;
          else if (topic == 'smarthome/livingroom/motion') {
            // Cập nhật trạng thái + animation
            motionDetected = payload == 'DETECTED';
            if (motionDetected && !_prevMotion) {
              _notif.showMotionAlert();
              _motionController.repeat(reverse: true);
              _logAlert('motion', 'Phát hiện chuyển động trong phòng khách');
            }
            if (!motionDetected) { _motionController.stop(); _motionController.reset(); }
            _prevMotion = motionDetected;
            // Lưu ý: PIR được xử lý bởi ESP32 - phát hiện chuyển động → bật đèn + tự động tắt sau 10 giây
            // App chỉ hiển thị trạng thái, không cần can thiệp logic PIR
            // Night mode để dành cho tương lai nếu cần thêm logic phức tạp hơn
          }
          else if (topic == 'smarthome/kitchen/gas') gasValue = double.tryParse(payload) ?? 0;
          else if (topic == 'smarthome/kitchen/gas/alert') {
            gasAlert = payload == 'DANGER';
            if (gasAlert && !_prevGasAlert) {
              _notif.showGasAlert();
              _logAlert('gas', 'Khí gas vượt ngưỡng nguy hiểm (${gasValue.toStringAsFixed(0)} ppm)');
            }
            if (!gasAlert && _prevGasAlert) _notif.cancelGasAlert();
            _prevGasAlert = gasAlert;
          }
          else if (topic == 'smarthome/outdoor/distance') distance = double.tryParse(payload) ?? 0;
          else if (topic == 'smarthome/kitchen/buzzer/status') buzzerMuted = payload == 'MUTED';
          else if (topic == 'smarthome/outdoor/gate/status') gateOpen = payload == 'OPEN';
          else if (topic == 'smarthome/outdoor/gate/auto/status') _gateAutoDetectEnabled = payload == 'ENABLED';
          else if (topic == 'smarthome/outdoor/light1/control') {
            // Nhận lệnh điều khiển thủ công đèn ngoài trời từ MQTT
            if (payload == 'AUTO') {
              _outdoorManualMode = false;
            } else if (payload == 'ON') {
              _outdoorManualMode = true;
              _outdoorManualOn = true;
            } else if (payload == 'OFF') {
              _outdoorManualMode = true;
              _outdoorManualOn = false;
            }
          }
          else if (topic.endsWith('/status') && topic != 'smarthome/outdoor/gate/status') {
            deviceStates[topic.replaceAll('/status', '')] = payload == 'ON';
          }
        });
      });
    } catch (e) {
      client.disconnect();
    }
  }

  void onConnected() {
    setState(() => connectionStatus = 'Đã kết nối');
    client.subscribe('smarthome/#', MqttQos.atMostOnce);
  }
  void onDisconnected() => setState(() => connectionStatus = 'Ngắt kết nối');
  bool get isConnected => connectionStatus == 'Đã kết nối';
  int get devicesOn => deviceStates.values.where((v) => v).length + (gateOpen ? 1 : 0);

  void publishMessage(String topic, String message) {
    if (client.connectionStatus?.state != MqttConnectionState.connected) return;
    final builder = MqttClientPayloadBuilder();
    builder.addString(message);
    client.publishMessage(topic, MqttQos.atMostOnce, builder.payload!);
  }

  /// Kiểm tra giờ hiện tại có nằm trong khung giờ ban đêm không.
  /// Hỗ trợ trường hợp qua đêm (vd: 20:00 → 06:00 hôm sau).
  bool isInNightMode() {
    final now = TimeOfDay.now();
    final nowMin = now.hour * 60 + now.minute;
    final startMin = _livingroomNightStart.hour * 60 + _livingroomNightStart.minute;
    final endMin = _livingroomNightEnd.hour * 60 + _livingroomNightEnd.minute;
    if (startMin <= endMin) {
      // Cùng ngày: vd 22:00 – 23:59
      return nowMin >= startMin && nowMin < endMin;
    } else {
      // Qua đêm: vd 20:00 – 06:00
      return nowMin >= startMin || nowMin < endMin;
    }
  }

  void _checkSchedules() {
    if (!isConnected) return;
    final now = TimeOfDay.now();
    _turnOnTimes.forEach((topic, time) {
      if (time != null && time.hour == now.hour && time.minute == now.minute) {
        if (deviceStates[topic] != true) {
          publishMessage(topic, 'ON');
          setState(() => deviceStates[topic] = true);
        }
      }
    });
    _turnOffTimes.forEach((topic, time) {
      if (time != null && time.hour == now.hour && time.minute == now.minute) {
        if (deviceStates[topic] != false) {
          publishMessage(topic, 'OFF');
          setState(() => deviceStates[topic] = false);
        }
      }
    });
  }

  void _showScheduleDialog(String title, String topic) {
    showDialog(
      context: context,
      builder: (ctx) {
        TimeOfDay? onTime = _turnOnTimes[topic];
        TimeOfDay? offTime = _turnOffTimes[topic];
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.surface,
              title: Text('Hẹn giờ: $title', style: const TextStyle(color: Colors.white)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ListTile(
                    title: const Text('Giờ tự động Bật', style: TextStyle(color: Colors.white70)),
                    trailing: Text(onTime?.format(context) ?? 'Chưa cài đặt', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold)),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: onTime ?? TimeOfDay.now());
                      if (t != null) setDialogState(() => onTime = t);
                    },
                  ),
                  ListTile(
                    title: const Text('Giờ tự động Tắt', style: TextStyle(color: Colors.white70)),
                    trailing: Text(offTime?.format(context) ?? 'Chưa cài đặt', style: const TextStyle(color: AppTheme.accentOrange, fontWeight: FontWeight.bold)),
                    onTap: () async {
                      final t = await showTimePicker(context: context, initialTime: offTime ?? TimeOfDay.now());
                      if (t != null) setDialogState(() => offTime = t);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      _turnOnTimes[topic] = null;
                      _turnOffTimes[topic] = null;
                    });
                    _saveSettings();
                    _logActivity('Xóa hẹn giờ', device: title);
                    Navigator.pop(ctx);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã xóa hẹn giờ'), backgroundColor: AppTheme.accentOrange));
                  },
                  child: const Text('Xóa Hẹn Giờ', style: TextStyle(color: AppTheme.accentOrange)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
                  onPressed: () {
                    setState(() {
                      _turnOnTimes[topic] = onTime;
                      _turnOffTimes[topic] = offTime;
                    });
                    _saveSettings();
                    _logActivity('Cài hẹn giờ', device: title,
                      value: [
                        if (onTime  != null) 'Bật ${onTime!.format(context)}',
                        if (offTime != null) 'Tắt ${offTime!.format(context)}',
                      ].join(' | '));
                    Navigator.pop(ctx);
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã lưu hẹn giờ'), backgroundColor: AppTheme.accent));
                  },
                  child: const Text('Lưu', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          }
        );
      }
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingAuth) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(child: CircularProgressIndicator(color: AppTheme.accent)),
      );
    }

    if (!_hasAccess) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.block_rounded, size: 80, color: AppTheme.accentOrange),
                const SizedBox(height: 24),
                const Text('Chưa được cấp quyền', style: TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                const Text('Tài khoản của bạn chưa được cấp quyền truy cập vào ngôi nhà nào. Vui lòng liên hệ Admin để được thêm vào danh sách.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 14, height: 1.5)),
                const SizedBox(height: 40),
                ElevatedButton.icon(
                  icon: const Icon(Icons.logout_rounded),
                  label: const Text('Đăng xuất / Chuyển tài khoản'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentOrange, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12)),
                  onPressed: _confirmSignOut,
                )
              ],
            ),
          ),
        ),
      );
    }

    final bg = isDarkMode ? AppTheme.background : const Color(0xFFF0F4F8);
    return Scaffold(
      backgroundColor: bg,
      bottomNavigationBar: _bottomNavBar(),
      body: SafeArea(
        child: Column(children: [
          _header(),
          Expanded(child: TabBarView(
            controller: _tabController,
            physics: const BouncingScrollPhysics(),
            children: [_dashboardTab(), _sensorsTab(), _controlsTab()],
          )),
        ]),
      ),
    );
  }

  Widget _bottomNavBar() {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        final idx = _tabController.index;
        final barBg = isDarkMode ? AppTheme.surface : Colors.white;
        final innerBg = isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8);
        final borderColor = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
        return Container(
          decoration: BoxDecoration(
            color: barBg,
            borderRadius: const BorderRadius.only(topLeft: Radius.circular(28), topRight: Radius.circular(28)),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDarkMode ? 0.4 : 0.12), blurRadius: 20, offset: const Offset(0, -4))],
          ),
          child: SafeArea(top: false, child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: innerBg,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: borderColor, width: 1)),
              child: Row(children: [
                _navItem(0, idx, Icons.dashboard_rounded, 'Tổng quan'),
                _navItem(1, idx, Icons.sensors_rounded, 'Cảm biến'),
                _navItem(2, idx, Icons.tune_rounded, 'Điều khiển'),
              ]),
            ),
          )),
        );
      },
    );
  }

  Widget _navItem(int tabIdx, int currentIdx, IconData icon, String label) {
    final selected = tabIdx == currentIdx;
    return Expanded(
      child: GestureDetector(
        onTap: () => _tabController.animateTo(tabIdx),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeInOut,
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            gradient: selected ? AppTheme.accentGradient : null,
            borderRadius: BorderRadius.circular(18),
            boxShadow: selected ? [BoxShadow(color: AppTheme.accent.withOpacity(0.35), blurRadius: 10, offset: const Offset(0, 2))] : null,
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: selected ? Colors.white : (isDarkMode ? Colors.white.withOpacity(0.45) : const Color(0xFF8B9EC8)), size: 20),
            const SizedBox(height: 3),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? Colors.white : (isDarkMode ? Colors.white.withOpacity(0.45) : const Color(0xFF8B9EC8)))),
          ]),
        ),
      ),
    );
  }

  // ---- HEADER ----
  Widget _header() {
    final headerGrad = isDarkMode
        ? AppTheme.headerGradient
        : const LinearGradient(colors: [Color(0xFFE8F0FE), Color(0xFFF0F4F8)]);
        
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      decoration: BoxDecoration(
        gradient: headerGrad,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Dòng trên cùng: Badge Online và Xin chào
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _onlineBadge(),
              Text('Xin chào 👋', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: isDarkMode ? Colors.white70 : Colors.black54)),
            ],
          ),
          const SizedBox(height: 16),
          // Dòng dưới: Tiêu đề và các nút
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.home_rounded, color: AppTheme.accent, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text('Smart Home', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold,
                    color: isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535))),
              ),
              
              if (_userRole == 'admin') 
                _buildHeaderBtn(Icons.manage_accounts_rounded, AppTheme.accent, _showManageAccessDialog),
              _buildHeaderBtn(isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded, AppTheme.accentWarm, () {
                setState(() => isDarkMode = !isDarkMode);
                _saveSettings();
              }),
              _buildHeaderBtn(Icons.logout_rounded, AppTheme.accentOrange, _confirmSignOut),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderBtn(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(left: 10),
        decoration: BoxDecoration(
          color: isDarkMode ? AppTheme.surfaceLight : const Color(0xFFDDE3EE),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }

  void _showManageAccessDialog() {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => ManageUsersPage(adminEmail: user.email!)));
    }
  }

  void _confirmSignOut() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Đăng xuất', style: TextStyle(color: Colors.white)),
        content: const Text('Bạn có chắc muốn đăng xuất khỏi ứng dụng?',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentOrange),
            onPressed: () async {
              Navigator.pop(ctx);
              await FirebaseAuth.instance.signOut();
            },
            child: const Text('Đăng xuất', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _onlineBadge() {
    return GestureDetector(
      onTap: () {
        if (!isConnected) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đang kết nối lại MQTT...'), duration: Duration(seconds: 1)));
          setupMqtt();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isConnected ? AppTheme.accent.withOpacity(0.15) : AppTheme.accentOrange.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isConnected ? AppTheme.accent.withOpacity(0.5) : AppTheme.accentOrange.withOpacity(0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(shape: BoxShape.circle, color: isConnected ? AppTheme.accent : AppTheme.accentOrange)),
        const SizedBox(width: 6),
        Text(isConnected ? 'Trực tuyến' : 'Ngoại tuyến', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: isConnected ? AppTheme.accent : AppTheme.accentOrange)),
      ]),
    ));
  }

  // ---- DASHBOARD TAB ----
  Widget _dashboardTab() {
    final securityOk = !gasAlert && !motionDetected;
    final bannerBg = isDarkMode ? AppTheme.surface : Colors.white;
    final bannerBorder = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), physics: const BouncingScrollPhysics(), children: [
      if (gasAlert) _gasAlertBanner(),
      // Overview banner
      Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: bannerBg, borderRadius: BorderRadius.circular(18),
          border: Border.all(color: bannerBorder),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 3))]),
        child: Row(children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(gradient: AppTheme.accentGradient, borderRadius: BorderRadius.circular(12),
              boxShadow: [BoxShadow(color: AppTheme.accent.withOpacity(0.4), blurRadius: 10)]),
            child: const Icon(Icons.analytics_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Thông tin tổng quan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textP)),
            const SizedBox(height: 2),
            Text('Dữ liệu cập nhật theo thời gian thực từ ESP32', style: TextStyle(fontSize: 11, color: textS)),
          ])),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: isConnected ? const Color(0xFF4ADE80).withOpacity(0.15) : AppTheme.accentOrange.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8)),
            child: Text(isConnected ? 'LIVE' : 'OFFLINE',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                color: isConnected ? const Color(0xFF4ADE80) : AppTheme.accentOrange)),
          ),
        ]),
      ),
      // Stats grid
      _sectionLabel('📊  Thống kê nhanh'),
      GridView.count(crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.6,
        children: [
          _statCard('🌡️', 'Nhiệt độ', '${temperature.toStringAsFixed(1)}°C', Colors.orangeAccent),
          _statCard('💧', 'Độ ẩm', '${humidity.toStringAsFixed(1)}%', Colors.lightBlueAccent),
          _statCard('💡', 'Thiết bị bật', '$devicesOn', AppTheme.accentWarm),
          _statCard('🔒', 'Bảo mật', securityOk ? 'AN TOÀN' : 'CẢNH BÁO', securityOk ? const Color(0xFF4ADE80) : AppTheme.accentOrange),
        ],
      ),
      const SizedBox(height: 4),
      _sectionLabel('🏠  Trạng thái theo phòng'),
      _roomSummaryCard('🛏', 'Phòng ngủ', '${temperature.toStringAsFixed(1)}°C · ${humidity.toStringAsFixed(0)}%', _bedroomLightsOn ? 'Đèn bật' : 'Đèn tắt', const Color(0xFFFFE66D)),
      _roomSummaryCard('🛋', 'Phòng khách', motionDetected ? 'Có người' : 'Không có người', (deviceStates['smarthome/livingroom/light1'] ?? false) ? 'Đèn bật' : 'Đèn tắt', const Color(0xFFA78BFA)),
      _roomSummaryCard('🍳', 'Nhà bếp', gasAlert ? '⚠️ Nguy hiểm' : 'Khí gas OK', (deviceStates['smarthome/kitchen/light1'] ?? false) ? 'Đèn bật' : 'Đèn tắt', gasAlert ? AppTheme.accentOrange : const Color(0xFF4ADE80)),
      _roomSummaryCard('🌳', 'Ngoài trời', '🌞 Ánh sáng: ${lightValue.toStringAsFixed(0)} · ${distance.toStringAsFixed(1)} cm', gateOpen ? 'Cổng mở' : 'Cổng đóng', const Color(0xFF34D399)),
      _sectionLabel('🚨  Lịch sử cảnh báo'),
      _alertHistorySection(),
    ]);
  }

  // ---- LỊCH SỬ CẢNH BÁO (Nhóm 4) ----
  Widget _alertHistorySection() {
    final bg = isDarkMode ? AppTheme.surface : Colors.white;
    final border = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('homes').doc('my_home')
          .collection('alertLogs')
          .orderBy('timestamp', descending: true)
          .limit(10)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(color: AppTheme.accent, strokeWidth: 2)),
          );
        }
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(vertical: 20),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
            child: Center(child: Text('✅ Không có cảnh báo nào gần đây', style: TextStyle(color: textS, fontSize: 13))),
          );
        }

        final docs = snapshot.data!.docs;
        return Container(
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
          child: Column(
            children: docs.asMap().entries.map((entry) {
              final i = entry.key;
              final data = entry.value.data() as Map<String, dynamic>;
              final type    = data['type']    as String? ?? 'unknown';
              final detail  = data['detail']  as String? ?? '';
              final ts      = data['timestamp'] as Timestamp?;
              final isGas   = type == 'gas';
              final color   = isGas ? AppTheme.accentOrange : const Color(0xFFA78BFA);
              final icon    = isGas ? Icons.local_fire_department_rounded : Icons.directions_walk_rounded;
              final timeStr = ts != null
                  ? _formatAlertTime(ts.toDate())
                  : 'Vừa xong';

              return Column(children: [
                if (i > 0) Divider(height: 1, color: border),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(children: [
                    Container(
                      width: 36, height: 36,
                      decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10)),
                      child: Icon(icon, color: color, size: 18),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(detail, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textP)),
                      const SizedBox(height: 2),
                      Text(timeStr, style: TextStyle(fontSize: 11, color: textS)),
                    ])),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                      child: Text(isGas ? 'Khí gas' : 'Cđộng', style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.bold)),
                    ),
                  ]),
                ),
              ]);
            }).toList(),
          ),
        );
      },
    );
  }

  String _formatAlertTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1)  return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24)   return '${diff.inHours} giờ trước';
    if (diff.inDays < 7)     return '${diff.inDays} ngày trước';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  bool get _bedroomLightsOn => (deviceStates['smarthome/bedroom/light1'] ?? false) || (deviceStates['smarthome/bedroom/light2'] ?? false);

  Widget _statCard(String emoji, String label, String value, Color color) {
    final bg = isDarkMode ? AppTheme.surface : Colors.white;
    final border = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
    final labelColor = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    final valueColor = isDarkMode ? color : color;
    return Container(
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.06), blurRadius: 8, offset: const Offset(0, 3))]),
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(emoji, style: const TextStyle(fontSize: 20)),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: valueColor)),
          Text(label, style: TextStyle(fontSize: 11, color: labelColor)),
        ]),
      ]),
    );
  }

  Widget _roomSummaryCard(String emoji, String room, String detail, String deviceInfo, Color color) {
    final bg = isDarkMode ? AppTheme.surface : Colors.white;
    final border = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(isDarkMode ? 0.2 : 0.06), blurRadius: 6, offset: const Offset(0, 2))]),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 22)),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(room, style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textP)),
          Text(detail, style: TextStyle(fontSize: 12, color: textS)),
        ])),
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: color.withOpacity(0.15), borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.4))),
          child: Text(deviceInfo, style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.bold)),
        ),
      ]),
    );
  }

  // ---- SENSORS TAB ----
  Widget _sensorsTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), physics: const BouncingScrollPhysics(), children: [
      _sectionLabel('🛏  Phòng ngủ'),
      SensorCard(title: 'Nhiệt độ', value: '${temperature.toStringAsFixed(1)} °C', icon: Icons.thermostat_rounded, color: Colors.orangeAccent, isDarkMode: isDarkMode),
      SensorCard(title: 'Độ ẩm', value: '${humidity.toStringAsFixed(1)} %', icon: Icons.water_drop_rounded, color: Colors.lightBlueAccent, isDarkMode: isDarkMode),
      _sectionLabel('🛋  Phòng khách'),
      _motionSensorCard(),
      _sectionLabel('🍳  Nhà bếp'),
      _gasSensorCard(),
      _sectionLabel('🌳  Ngoài trời'),
      SensorCard(title: 'Ánh sáng (LDR)', value: lightValue.toStringAsFixed(0), icon: Icons.wb_sunny_rounded, color: Colors.amberAccent, isDarkMode: isDarkMode),
      SensorCard(title: 'HC-SR04 (Khoảng cách cổng)', value: '${distance.toStringAsFixed(1)} cm', icon: Icons.social_distance_rounded, color: const Color(0xFF34D399), isDarkMode: isDarkMode),
    ]);
  }

  Widget _motionSensorCard() {
    return AnimatedBuilder(animation: _motionAnimation, builder: (context, _) {
      return Transform.translate(
        offset: Offset(0, motionDetected ? _motionAnimation.value : 0),
        child: SensorCard(title: 'Cảm biến chuyển động (PIR)', value: motionDetected ? '🚶 Phát hiện chuyển động!' : 'Không có chuyển động', icon: Icons.directions_walk_rounded, color: const Color(0xFFA78BFA), isAlert: motionDetected, isDarkMode: isDarkMode),
      );
    });
  }

  Widget _gasSensorCard() {
    if (!gasAlert) return SensorCard(title: 'Cảm biến khí gas', value: '${gasValue.toStringAsFixed(0)} ppm', icon: Icons.local_fire_department_rounded, color: AppTheme.accentOrange, isDarkMode: isDarkMode);
    return AnimatedBuilder(animation: _pulseAnimation, builder: (context, _) {
      return Transform.scale(scale: 0.98 + (_pulseAnimation.value - 0.9) * 0.2,
        child: SensorCard(title: 'Cảm biến khí gas', value: '⚠️ ${gasValue.toStringAsFixed(0)} ppm - NGUY HIỂM!', icon: Icons.local_fire_department_rounded, color: AppTheme.accentOrange, isAlert: true, isDarkMode: isDarkMode),
      );
    });
  }

  // ---- CONTROLS TAB ----
  Widget _controlsTab() {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), physics: const BouncingScrollPhysics(), children: [
      if (gasAlert) _gasAlertBanner(),
      _sectionLabel('🛏  Phòng ngủ'),
      _deviceCard('Đèn phòng ngủ 1', 'smarthome/bedroom/light1', const Color(0xFFFFE66D)),
      _deviceCard('Đèn phòng ngủ 2', 'smarthome/bedroom/light2', const Color(0xFFFFE66D)),
      _sectionLabel('🛋  Phòng khách'),
      _pirInfoBadge(),
      _livingroomNightModeCard(),
      _deviceCard('Đèn phòng khách', 'smarthome/livingroom/light1', const Color(0xFFA78BFA)),
      _sectionLabel('🍳  Nhà bếp'),
      _gasInfoBadge(),
      _deviceCard('Đèn nhà bếp', 'smarthome/kitchen/light1', const Color(0xFFFB923C)),
      _sectionLabel('🌳  Ngoài trời'),
      _outdoorLightCard(),
      _gateControlCard(),
      _gateAutoDetectCard(),
    ]);
  }

  Widget _deviceCard(String title, String topic, Color color) {
    final isOn = deviceStates[topic] ?? false;
    return DeviceCard(
      title: title, subtitle: topic.split('/').sublist(1).join(' · '),
      isOn: isOn, icon: Icons.lightbulb_rounded, accentColor: color,
      isDarkMode: isDarkMode,
      onToggle: (v) {
        setState(() => deviceStates[topic] = v);
        publishMessage(topic, v ? 'ON' : 'OFF');
        _logActivity(v ? 'Bật thiết bị' : 'Tắt thiết bị', device: title, value: v ? 'ON' : 'OFF');
      },
      onTimerTap: () => _showScheduleDialog(title, topic),
    );
  }

  Widget _pirInfoBadge() {
    if (!motionDetected) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: const Color(0xFFA78BFA).withOpacity(0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFA78BFA).withOpacity(0.4))),
      child: const Row(children: [Icon(Icons.directions_walk_rounded, color: Color(0xFFA78BFA), size: 18), SizedBox(width: 8), Text('🚶 Phát hiện chuyển động! Đèn tự bật.', style: TextStyle(color: Color(0xFFA78BFA), fontSize: 13, fontWeight: FontWeight.w600))]),
    );
  }

  Widget _gasInfoBadge() {
    if (!gasAlert) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(color: AppTheme.accentOrange.withOpacity(0.15), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.accentOrange.withOpacity(0.4))),
      child: const Row(children: [Icon(Icons.warning_amber_rounded, color: AppTheme.accentOrange, size: 18), SizedBox(width: 8), Text('⚠️ Khí gas nguy hiểm! Tắt còi bên dưới.', style: TextStyle(color: AppTheme.accentOrange, fontSize: 13, fontWeight: FontWeight.w600))]),
    );
  }

  // --- Đèn ngoài trời: card điều khiển thủ công + tự động ---
  Widget _outdoorLightCard() {
    // Trạng thái hiển thị: nếu thủ công thì dùng _outdoorManualOn, nếu tự động thì dùng LDR/deviceStates
    final autoIsOn = deviceStates['smarthome/outdoor/light1'] ?? false;
    final displayOn = _outdoorManualMode ? _outdoorManualOn : autoIsOn;
    const color = Color(0xFF34D399);
    final bg = displayOn ? color.withOpacity(0.1) : (isDarkMode ? AppTheme.surface : Colors.white);
    final border = displayOn ? color.withOpacity(0.4) : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE));
    final iconBg = isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8);
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    final chipBg = isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: border, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 46, height: 46,
            decoration: BoxDecoration(color: displayOn ? color : iconBg, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.yard_rounded, color: displayOn ? Colors.white : textS, size: 24)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Đèn sân vườn', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textP)),
            Text(
              _outdoorManualMode ? '🔧 Chế độ thủ công' : '⚡ Tự động theo cảm biến LDR',
              style: TextStyle(fontSize: 11, color: textS),
            ),
          ])),
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: displayOn ? const Color(0xFF4ADE80) : textS.withOpacity(0.3))),
          const SizedBox(width: 6),
          Text(displayOn ? 'Đang bật' : 'Đang tắt', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: displayOn ? const Color(0xFF4ADE80) : textS)),
        ]),
        const SizedBox(height: 12),
        // Nút chuyển chế độ tự động / thủ công
        Row(children: [
          Expanded(child: GestureDetector(
            onTap: () {
              setState(() => _outdoorManualMode = false);
              publishMessage('smarthome/outdoor/light1/control', 'AUTO');
              _logActivity('Chế độ đèn ngoài trời', device: 'Đèn ngoài trời', value: 'Tự động (LDR)');
              _saveSettings();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('🔄 Đèn ngoài trời: chế độ tự động (LDR)'),
                backgroundColor: Color(0xFF34D399), duration: Duration(seconds: 2)));
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 38,
              decoration: BoxDecoration(
                gradient: !_outdoorManualMode ? AppTheme.accentGradient : null,
                color: _outdoorManualMode ? chipBg : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _outdoorManualMode ? (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE)) : Colors.transparent)),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.auto_mode_rounded, size: 16, color: !_outdoorManualMode ? Colors.white : textS),
                const SizedBox(width: 5),
                Text('Tự động', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: !_outdoorManualMode ? Colors.white : textS)),
              ]),
            ),
          )),
          const SizedBox(width: 8),
          Expanded(child: GestureDetector(
            onTap: () {
              setState(() { _outdoorManualMode = true; _outdoorManualOn = true; });
              publishMessage('smarthome/outdoor/light1/control', 'ON');
              _logActivity('Chế độ đèn ngoài trời', device: 'Đèn ngoài trời', value: 'Bật thủ công');
              _saveSettings();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 38,
              decoration: BoxDecoration(
                color: (_outdoorManualMode && _outdoorManualOn) ? color.withOpacity(0.2) : chipBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: (_outdoorManualMode && _outdoorManualOn) ? color.withOpacity(0.6) : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE)))),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lightbulb_rounded, size: 16, color: (_outdoorManualMode && _outdoorManualOn) ? color : textS),
                const SizedBox(width: 5),
                Text('Bật', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: (_outdoorManualMode && _outdoorManualOn) ? color : textS)),
              ]),
            ),
          )),
          const SizedBox(width: 8),
          Expanded(child: GestureDetector(
            onTap: () {
              setState(() { _outdoorManualMode = true; _outdoorManualOn = false; });
              publishMessage('smarthome/outdoor/light1/control', 'OFF');
              _logActivity('Chế độ đèn ngoài trời', device: 'Đèn ngoài trời', value: 'Tắt thủ công');
              _saveSettings();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 38,
              decoration: BoxDecoration(
                color: (_outdoorManualMode && !_outdoorManualOn) ? AppTheme.accentOrange.withOpacity(0.2) : chipBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: (_outdoorManualMode && !_outdoorManualOn) ? AppTheme.accentOrange.withOpacity(0.6) : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE)))),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lightbulb_outline_rounded, size: 16, color: (_outdoorManualMode && !_outdoorManualOn) ? AppTheme.accentOrange : textS),
                const SizedBox(width: 5),
                Text('Tắt', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: (_outdoorManualMode && !_outdoorManualOn) ? AppTheme.accentOrange : textS)),
              ]),
            ),
          )),
        ]),
      ]),
    );
  }

  // --- Card cấu hình giờ ban đêm cho đèn phòng khách (PIR) ---
  Widget _livingroomNightModeCard() {
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    final bg = isDarkMode ? AppTheme.surface : Colors.white;
    final border = isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE);
    const color = Color(0xFFA78BFA);

    String fmtTime(TimeOfDay t) {
      final h = t.hour.toString().padLeft(2, '0');
      final m = t.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: _livingroomNightModeEnabled ? color.withOpacity(0.08) : bg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _livingroomNightModeEnabled ? color.withOpacity(0.4) : border, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 42, height: 42,
            decoration: BoxDecoration(color: _livingroomNightModeEnabled ? color.withOpacity(0.2) : (isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8)), borderRadius: BorderRadius.circular(12)),
            child: Icon(Icons.nights_stay_rounded, color: _livingroomNightModeEnabled ? color : textS, size: 22)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Cảm biến phòng khách: chỉ ban đêm', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: textP)),
            Text(
              _livingroomNightModeEnabled
                ? '🌙 Hoạt động: ${fmtTime(_livingroomNightStart)} – ${fmtTime(_livingroomNightEnd)}'
                : 'Hiện hoạt động cả ngày',
              style: TextStyle(fontSize: 11, color: textS),
            ),
          ])),
          Switch(
            value: _livingroomNightModeEnabled,
            onChanged: (v) {
              setState(() => _livingroomNightModeEnabled = v);
              _saveSettings();
            },
            activeColor: Colors.white,
            activeTrackColor: color,
            inactiveThumbColor: isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8),
            inactiveTrackColor: isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8),
          ),
        ]),
        if (_livingroomNightModeEnabled) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: GestureDetector(
              onTap: () async {
                final t = await showTimePicker(context: context, initialTime: _livingroomNightStart,
                  helpText: 'Giờ bắt đầu ban đêm');
                if (t != null) {
                  setState(() => _livingroomNightStart = t);
                  _saveSettings();
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8), borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Bắt đầu', style: TextStyle(fontSize: 11, color: textS)),
                  const SizedBox(height: 2),
                  Text(fmtTime(_livingroomNightStart), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
                ]),
              ),
            )),
            const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.white38)),
            Expanded(child: GestureDetector(
              onTap: () async {
                final t = await showTimePicker(context: context, initialTime: _livingroomNightEnd,
                  helpText: 'Giờ kết thúc ban đêm (sáng hôm sau)');
                if (t != null) {
                  setState(() => _livingroomNightEnd = t);
                  _saveSettings();
                }
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8), borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Kết thúc', style: TextStyle(fontSize: 11, color: textS)),
                  const SizedBox(height: 2),
                  Text(fmtTime(_livingroomNightEnd), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
                ]),
              ),
            )),
          ]),
          const SizedBox(height: 8),
          Text(
            '💡 Cảm biến PIR từ ESP32 luôn phát hiện chuyển động → bật đèn (tự động tắt sau 10 giây). Cài đặt này dùng để ghi log và tương lai có thể mở rộng chức năng.',
            style: TextStyle(fontSize: 11, color: textS, height: 1.5),
          ),
        ],
      ]),
    );
  }

  Widget _gateControlCard() {
    return GateControlCard(
      isOpen: gateOpen,
      isDarkMode: isDarkMode,
      onOpen:  () { setState(() => gateOpen = true);  publishMessage('smarthome/outdoor/gate', 'OPEN');  _logActivity('Mở cổng', device: 'Cổng', value: 'Mở'); },
      onClose: () { setState(() => gateOpen = false); publishMessage('smarthome/outdoor/gate', 'CLOSE'); _logActivity('Đóng cổng', device: 'Cổng', value: 'Đóng'); },
    );
  }

  Widget _gateAutoDetectCard() {
    const color = Color(0xFFEC4899);
    final bg = _gateAutoDetectEnabled ? color.withOpacity(0.1) : (isDarkMode ? AppTheme.surface : Colors.white);
    final border = _gateAutoDetectEnabled ? color.withOpacity(0.4) : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE));
    final iconBg = isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8);
    final textP = isDarkMode ? AppTheme.textPrimary : const Color(0xFF1A2535);
    final textS = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    final chipBg = isDarkMode ? AppTheme.surfaceLight : const Color(0xFFEEF2F8);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: border, width: 1.5)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: 46, height: 46,
            decoration: BoxDecoration(color: _gateAutoDetectEnabled ? color : iconBg, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.sensors_rounded, color: _gateAutoDetectEnabled ? Colors.white : textS, size: 24)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Phát hiện tự động', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: textP)),
            Text(
              _gateAutoDetectEnabled ? '📡 Cảm biến HC-SR04 hoạt động' : '🔐 Chế độ thủ công',
              style: TextStyle(fontSize: 11, color: textS),
            ),
          ])),
          Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: _gateAutoDetectEnabled ? const Color(0xFF4ADE80) : textS.withOpacity(0.3))),
          const SizedBox(width: 6),
          Text(_gateAutoDetectEnabled ? 'Bật' : 'Tắt', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _gateAutoDetectEnabled ? const Color(0xFF4ADE80) : textS)),
        ]),
        const SizedBox(height: 12),
        // Nút bật/tắt phát hiện tự động
        Row(children: [
          Expanded(child: GestureDetector(
            onTap: () {
              setState(() => _gateAutoDetectEnabled = true);
              publishMessage('smarthome/outdoor/gate/auto', 'ON');
              _logActivity('Phát hiện cổng tự động', device: 'Cổng', value: 'Bật');
              _saveSettings();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('📡 Phát hiện tự động: BẬT - Cảm biến sẽ tự mở cổng'),
                backgroundColor: Color(0xFFEC4899), duration: Duration(seconds: 2)));
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 38,
              decoration: BoxDecoration(
                gradient: _gateAutoDetectEnabled ? AppTheme.accentGradient : null,
                color: _gateAutoDetectEnabled ? null : chipBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _gateAutoDetectEnabled ? Colors.transparent : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE)))),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.sensors_rounded, size: 16, color: _gateAutoDetectEnabled ? Colors.white : textS),
                const SizedBox(width: 5),
                Text('Tự động', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: _gateAutoDetectEnabled ? Colors.white : textS)),
              ]),
            ),
          )),
          const SizedBox(width: 8),
          Expanded(child: GestureDetector(
            onTap: () {
              setState(() => _gateAutoDetectEnabled = false);
              publishMessage('smarthome/outdoor/gate/auto', 'OFF');
              _logActivity('Phát hiện cổng tự động', device: 'Cổng', value: 'Tắt');
              _saveSettings();
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('🔐 Phát hiện tự động: TẮT - Chỉ điều khiển thủ công'),
                backgroundColor: Color(0xFFEC4899), duration: Duration(seconds: 2)));
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250), height: 38,
              decoration: BoxDecoration(
                color: !_gateAutoDetectEnabled ? chipBg : null,
                gradient: !_gateAutoDetectEnabled ? AppTheme.accentGradient : null,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: !_gateAutoDetectEnabled ? Colors.transparent : (isDarkMode ? AppTheme.cardBorder : const Color(0xFFDDE3EE)))),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.lock_rounded, size: 16, color: !_gateAutoDetectEnabled ? Colors.white : textS),
                const SizedBox(width: 5),
                Text('Thủ công', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: !_gateAutoDetectEnabled ? Colors.white : textS)),
              ]),
            ),
          )),
        ]),
      ]),
    );
  }

  // ---- GAS ALERT BANNER ----
  Widget _gasAlertBanner() {
    return AnimatedBuilder(animation: _pulseAnimation, builder: (ctx, _) {
      return Transform.scale(scale: 0.98 + (_pulseAnimation.value - 0.9) * 0.2,
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          decoration: BoxDecoration(gradient: AppTheme.dangerGradient, borderRadius: BorderRadius.circular(18),
            boxShadow: [BoxShadow(color: AppTheme.accentOrange.withOpacity(0.4), blurRadius: 16, offset: const Offset(0, 6))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.warning_amber_rounded, color: Colors.white, size: 26),
              SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('⚠️ CẢNH BÁO RÒ RỈ KHÍ GAS!', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)),
                Text('Mức khí gas vượt ngưỡng an toàn!', style: TextStyle(fontSize: 11, color: Colors.white70)),
              ])),
            ]),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                if (buzzerMuted) {
                  publishMessage('smarthome/kitchen/buzzer', 'ON');
                  setState(() => buzzerMuted = false);
                  _logActivity('Bật còi báo động', device: 'Còi bếp', value: 'ON');
                } else {
                  publishMessage('smarthome/kitchen/buzzer', 'OFF');
                  setState(() => buzzerMuted = true);
                  _logActivity('Tắt còi báo động', device: 'Còi bếp', value: 'MUTED');
                }
              },
              child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(color: buzzerMuted ? Colors.white.withOpacity(0.2) : Colors.white, borderRadius: BorderRadius.circular(10)),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(buzzerMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded, size: 16, color: buzzerMuted ? Colors.white70 : AppTheme.accentOrange),
                  const SizedBox(width: 6),
                  Text(buzzerMuted ? 'Còi đã tắt — Nhấn để bật lại' : 'Tắt còi báo động',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: buzzerMuted ? Colors.white70 : AppTheme.accentOrange)),
                ]),
              ),
            ),
          ]),
        ),
      );
    });
  }

  // ---- SECTION LABEL ----
  Widget _sectionLabel(String text) {
    final color = isDarkMode ? AppTheme.textSecondary : const Color(0xFF6B7FA8);
    return Padding(padding: const EdgeInsets.only(top: 10, bottom: 8),
      child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color, letterSpacing: 0.5)));
  }
}
