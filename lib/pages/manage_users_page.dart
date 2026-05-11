import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../app_theme.dart';

class ManageUsersPage extends StatefulWidget {
  final String adminEmail;
  const ManageUsersPage({super.key, required this.adminEmail});

  @override
  State<ManageUsersPage> createState() => _ManageUsersPageState();
}

class _ManageUsersPageState extends State<ManageUsersPage>
    with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  String _logSearchQuery = '';
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  void _addUser() async {
    final email = _emailController.text.trim();
    final name = _nameController.text.trim();
    if (email.isEmpty) return;
    
    final safeEmail = email.replaceAll('.', ',');
    final updates = <String, dynamic>{
      'sharedWithEmails': FieldValue.arrayUnion([email])
    };
    if (name.isNotEmpty) {
      updates['userProfiles.$safeEmail'] = name;
    }

    await FirebaseFirestore.instance.collection('homes').doc('my_home').update(updates);
    
    _emailController.clear();
    _nameController.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã thêm thành viên!'), backgroundColor: AppTheme.accent),
      );
    }
  }

  void _removeUser(String email) async {
    final safeEmail = email.replaceAll('.', ',');
    await FirebaseFirestore.instance.collection('homes').doc('my_home').update({
      'sharedWithEmails': FieldValue.arrayRemove([email]),
      'userProfiles.$safeEmail': FieldValue.delete(),
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xóa quyền truy cập!'), backgroundColor: AppTheme.accentOrange),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Quản lý thành viên',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.accent,
          labelColor: AppTheme.accent,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(icon: Icon(Icons.people_rounded, size: 18), text: 'Thành viên'),
            Tab(icon: Icon(Icons.history_rounded, size: 18), text: 'Nhật ký'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _membersTab(),
          _activityLogTab(),
        ],
      ),
    );
  }

  // ---- TAB THÀNH VIÊN ----
  Widget _membersTab() {
    return Padding(
      padding: const EdgeInsets.all(20.0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Thêm thành viên mới',
            style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            flex: 4,
            child: TextField(
              controller: _emailController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Nhập email...',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true, fillColor: AppTheme.surface,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 1,
            child: TextField(
              controller: _nameController,
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Quan hệ',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true, fillColor: AppTheme.surface,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),
          ),
          const SizedBox(width: 12),
          ElevatedButton(
            onPressed: _addUser,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              padding: const EdgeInsets.all(14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Icon(Icons.person_add_rounded, color: Colors.white),
          ),
        ]),
        const SizedBox(height: 28),
        const Text('Danh sách có quyền truy cập',
            style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 12),
        Expanded(
          child: StreamBuilder<DocumentSnapshot>(
            stream: FirebaseFirestore.instance.collection('homes').doc('my_home').snapshots(),
            builder: (context, snapshot) {
              if (!snapshot.hasData)
                return const Center(child: CircularProgressIndicator(color: AppTheme.accent));
              final data = snapshot.data!.data() as Map<String, dynamic>?;
              if (data == null) return const Text('Không có dữ liệu', style: TextStyle(color: Colors.white70));
              final sharedWith = List<String>.from(data['sharedWithEmails'] ?? []);
              final userProfiles = data['userProfiles'] as Map<String, dynamic>? ?? {};
              return ListView(physics: const BouncingScrollPhysics(), children: [
                _userTile(widget.adminEmail, isAdmin: true, name: userProfiles[widget.adminEmail.replaceAll('.', ',')]?.toString()),
                const SizedBox(height: 8),
                ...sharedWith.map((email) => Padding(
                  padding: const EdgeInsets.only(bottom: 8.0),
                  child: _userTile(email, isAdmin: false, name: userProfiles[email.replaceAll('.', ',')]?.toString()),
                )),
              ]);
            },
          ),
        ),
      ]),
    );
  }

  // ---- TAB NHẬT KÝ THAO TÁC ----
  Widget _activityLogTab() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('homes').doc('my_home').snapshots(),
      builder: (context, homeSnap) {
        final homeData = homeSnap.data?.data() as Map<String, dynamic>? ?? {};
        final userProfiles = homeData['userProfiles'] as Map<String, dynamic>? ?? {};

        return Column(children: [
          // Nút xóa nhật ký cũ (chỉ admin)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(children: [
              const Icon(Icons.info_outline_rounded, color: Colors.white38, size: 14),
              const SizedBox(width: 6),
              const Expanded(
                child: Text('50 thao tác gần nhất được hiển thị',
                    style: TextStyle(color: Colors.white38, fontSize: 12)),
              ),
              TextButton.icon(
                onPressed: _confirmClearLogs,
                icon: const Icon(Icons.delete_sweep_rounded, size: 16, color: AppTheme.accentOrange),
                label: const Text('Xóa nhật ký', style: TextStyle(color: AppTheme.accentOrange, fontSize: 12)),
              ),
            ]),
          ),
          // Bộ lọc tìm kiếm
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (val) => setState(() => _logSearchQuery = val.toLowerCase()),
              style: const TextStyle(color: Colors.white, fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Lọc theo tên người dùng, email...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white38, size: 18),
                filled: true, fillColor: AppTheme.surfaceLight,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          const Divider(color: Colors.white12, height: 1),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: FirebaseFirestore.instance
                  .collection('homes').doc('my_home')
                  .collection('activityLogs')
                  .orderBy('timestamp', descending: true)
                  .limit(50)
                  .snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: AppTheme.accent, strokeWidth: 2));
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.history_toggle_off_rounded, color: Colors.white24, size: 48),
                      SizedBox(height: 12),
                      Text('Chưa có thao tác nào được ghi lại',
                          style: TextStyle(color: Colors.white38, fontSize: 14)),
                    ]),
                  );
                }

                var docs = snapshot.data!.docs;
                if (_logSearchQuery.isNotEmpty) {
                  docs = docs.where((d) {
                    final data = d.data() as Map<String, dynamic>;
                    final email = data['userEmail'] as String? ?? '';
                    final name = userProfiles[email.replaceAll('.', ',')]?.toString() ?? '';
                    return email.toLowerCase().contains(_logSearchQuery) || 
                           name.toLowerCase().contains(_logSearchQuery);
                  }).toList();
                }

                if (docs.isEmpty) {
                  return const Center(
                    child: Text('Không tìm thấy nhật ký phù hợp',
                        style: TextStyle(color: Colors.white38, fontSize: 14)),
                  );
                }

                return ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: docs.length,
                  separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1, indent: 72),
                  itemBuilder: (context, i) {
                    final data = docs[i].data() as Map<String, dynamic>;
                    final action   = data['action']    as String? ?? '';
                    final device   = data['device']    as String?;
                    final value    = data['value']     as String?;
                    final email    = data['userEmail'] as String? ?? 'Không rõ';
                    final role     = data['userRole']  as String? ?? '';
                    final ts       = data['timestamp'] as Timestamp?;
                    final isAdmin  = role == 'admin';
                    final timeStr  = ts != null ? _formatTime(ts.toDate()) : 'Vừa xong';
                    
                    final profileName = userProfiles[email.replaceAll('.', ',')]?.toString();
                    final displayName = (profileName != null && profileName.isNotEmpty) 
                        ? profileName 
                        : email.split('@').first;

                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      leading: CircleAvatar(
                        backgroundColor: isAdmin
                            ? AppTheme.accentOrange.withOpacity(0.15)
                            : AppTheme.accent.withOpacity(0.15),
                        child: Icon(
                          isAdmin ? Icons.shield_rounded : Icons.person_rounded,
                          color: isAdmin ? AppTheme.accentOrange : AppTheme.accent,
                          size: 20,
                        ),
                      ),
                      title: RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 13, color: Colors.white),
                          children: [
                            TextSpan(
                              text: displayName,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            const TextSpan(text: '  '),
                            TextSpan(text: action, style: const TextStyle(color: Colors.white70)),
                            if (device != null) ...[
                              const TextSpan(text: ' — '),
                              TextSpan(
                                text: device,
                                style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ],
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(children: [
                          if (value != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceLight,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(value,
                                  style: const TextStyle(fontSize: 11, color: Colors.white60)),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(timeStr,
                              style: const TextStyle(fontSize: 11, color: Colors.white38)),
                        ]),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ]);
      }
    );
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1)  return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24)   return '${diff.inHours} giờ trước';
    if (diff.inDays < 7)     return '${diff.inDays} ngày trước';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.day}/${dt.month} $h:$m';
  }

  void _confirmClearLogs() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Xóa nhật ký', style: TextStyle(color: Colors.white)),
        content: const Text('Xóa toàn bộ nhật ký thao tác? Không thể khôi phục.',
            style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentOrange),
            onPressed: () async {
              Navigator.pop(ctx);
              await _clearActivityLogs();
            },
            child: const Text('Xóa tất cả', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _clearActivityLogs() async {
    final coll = FirebaseFirestore.instance
        .collection('homes').doc('my_home').collection('activityLogs');
    final docs = await coll.get();
    final batch = FirebaseFirestore.instance.batch();
    for (final d in docs.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xóa nhật ký thao tác'), backgroundColor: AppTheme.accentOrange),
      );
    }
  }

  Widget _userTile(String email, {required bool isAdmin, String? name}) {
    final displayName = (name != null && name.isNotEmpty) ? name : email.split('@').first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surface, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.cardBorder),
      ),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: isAdmin
              ? AppTheme.accentOrange.withOpacity(0.2)
              : AppTheme.accent.withOpacity(0.2),
          child: Icon(isAdmin ? Icons.shield_rounded : Icons.person_rounded,
              color: isAdmin ? AppTheme.accentOrange : AppTheme.accent, size: 20),
        ),
        const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(displayName, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
          Text(isAdmin ? 'Chủ nhà ($email)' : '$email',
              style: TextStyle(
                  color: isAdmin ? AppTheme.accentOrange : Colors.white54, fontSize: 12)),
        ])),
        if (!isAdmin)
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.accentOrange),
            onPressed: () => _showDeleteConfirm(email),
          ),
      ]),
    );
  }

  void _showDeleteConfirm(String email) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Xóa quyền truy cập', style: TextStyle(color: Colors.white)),
        content: Text('Bạn có chắc muốn xóa quyền điều khiển của\n$email?',
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Hủy', style: TextStyle(color: Colors.white54))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accentOrange),
            onPressed: () { Navigator.pop(ctx); _removeUser(email); },
            child: const Text('Xóa', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}
