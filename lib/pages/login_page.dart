import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'dart:ui';
import '../app_theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with SingleTickerProviderStateMixin {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isLoading = false;

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _fadeAnimation = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _animController.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.accentOrange,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showSuccess(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.accent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _showError('Vui lòng nhập đầy đủ Email và Mật khẩu');
      return;
    }

    setState(() => _isLoading = true);

    try {
      // Luôn thử đăng nhập trước
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // StreamBuilder trong main.dart sẽ tự động chuyển sang SmartHomePage
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') {
        // Lần đầu đăng nhập → tự động tạo tài khoản
        try {
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: email,
            password: password,
          );
          _showSuccess('Tài khoản mới đã được tạo. Đang kiểm tra quyền truy cập...');
          // StreamBuilder sẽ tự điều hướng
        } on FirebaseAuthException catch (e2) {
          if (mounted) setState(() => _isLoading = false);
          switch (e2.code) {
            case 'weak-password':
              _showError('Mật khẩu quá yếu (cần ít nhất 6 ký tự)');
              break;
            case 'invalid-email':
              _showError('Định dạng email không hợp lệ');
              break;
            default:
              _showError('Lỗi tạo tài khoản: ${e2.code}');
          }
        } catch (e2) {
          if (mounted) setState(() => _isLoading = false);
          _showError('Lỗi hệ thống: $e2');
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
        switch (e.code) {
          case 'invalid-credential':
          case 'wrong-password':
            _showError('Sai email hoặc mật khẩu!');
            break;
          case 'invalid-email':
            _showError('Định dạng email không hợp lệ');
            break;
          case 'user-disabled':
            _showError('Tài khoản này đã bị khóa');
            break;
          case 'too-many-requests':
            _showError('Đăng nhập sai quá nhiều lần. Vui lòng thử lại sau.');
            break;
          case 'network-request-failed':
            _showError('Lỗi mạng, vui lòng kiểm tra kết nối internet!');
            break;
          default:
            _showError('Lỗi xác thực: ${e.code}');
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
      _showError('Lỗi hệ thống: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Stack(
        children: [
          // Background Gradient Orbs
          Positioned(
            top: -100,
            left: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.accent.withOpacity(0.3),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 100, sigmaY: 100),
                child: Container(),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            right: -50,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.accentWarm.withOpacity(0.2),
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 100, sigmaY: 100),
                child: Container(),
              ),
            ),
          ),

          // Main Content
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: FadeTransition(
                  opacity: _fadeAnimation,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      // Logo / Icon
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppTheme.surface.withOpacity(0.5),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.accent.withOpacity(0.3)),
                        ),
                        child: const Icon(
                          Icons.home_rounded,
                          size: 60,
                          color: AppTheme.accent,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Smart Home',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Đăng nhập để điều khiển ngôi nhà của bạn',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.white.withOpacity(0.6),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 48),

                      // Glassmorphism Card
                      ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.05),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white.withOpacity(0.1)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildTextField(
                                  controller: _emailController,
                                  hint: 'Email',
                                  icon: Icons.email_rounded,
                                  keyboardType: TextInputType.emailAddress,
                                ),
                                const SizedBox(height: 20),
                                _buildTextField(
                                  controller: _passwordController,
                                  hint: 'Mật khẩu (ít nhất 6 ký tự)',
                                  icon: Icons.lock_rounded,
                                  isPassword: true,
                                ),
                                const SizedBox(height: 32),
                                _buildButton(
                                  text: 'Đăng nhập',
                                  onPressed: _isLoading ? null : _submit,
                                ),
                                const SizedBox(height: 16),
                                // Ghi chú nhỏ cho người dùng lần đầu
                                Text(
                                  'Lần đầu đăng nhập? Hệ thống sẽ tự tạo tài khoản cho bạn.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withOpacity(0.4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Loading Indicator
          if (_isLoading)
            Container(
              color: Colors.black54,
              child: const Center(
                child: CircularProgressIndicator(color: AppTheme.accent),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    bool isPassword = false,
  }) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      obscureText: isPassword,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: Colors.white.withOpacity(0.4)),
        prefixIcon: Icon(icon, color: Colors.white.withOpacity(0.6)),
        filled: true,
        fillColor: Colors.black.withOpacity(0.2),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppTheme.accent),
        ),
      ),
    );
  }

  Widget _buildButton({required String text, required VoidCallback? onPressed}) {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: onPressed == null
            ? null
            : const LinearGradient(
                colors: [AppTheme.accent, Color(0xFF2BAE8E)],
              ),
        color: onPressed == null ? Colors.grey.withOpacity(0.3) : null,
        boxShadow: onPressed == null
            ? []
            : [
                BoxShadow(
                  color: AppTheme.accent.withOpacity(0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                )
              ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
