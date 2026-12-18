import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/env_config.dart';
import '../../../core/utils/formatters.dart';
import 'auth_providers.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _emailFormKey = GlobalKey<FormState>();
  final _phoneFormKey = GlobalKey<FormState>();

  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _otpCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _otpSent = false;
  bool _loading = false;
  bool _obscurePassword = true;
  String? _statusMessage;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _otpCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitEmailAuth() async {
    if (!(_emailFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
      _statusMessage = null;
    });
    try {
      final repo = ref.read(authRepositoryProvider);
      if (_isSignUp) {
        await repo.signUpWithEmailPassword(
          fullName: _nameCtrl.text,
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
        setState(() => _statusMessage = 'Verification email sent. Please verify your email before signing in.');
      } else {
        await repo.signInWithEmailPassword(
          email: _emailCtrl.text,
          password: _passwordCtrl.text,
        );
        await ref.read(authSessionProvider.notifier).refreshProfile();
      }
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendOtp() async {
    if (!(_phoneFormKey.currentState?.validate() ?? false)) return;
    final phone = Validators.normalizeIndianMobile(_phoneCtrl.text);
    if (phone == null) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPhoneOtp(phone);
      setState(() {
        _otpSent = true;
        _statusMessage = 'OTP sent to $phone';
      });
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyOtp() async {
    final phone = Validators.normalizeIndianMobile(_phoneCtrl.text);
    if (phone == null || _otpCtrl.text.trim().length < 4) {
      setState(() => _errorMessage = 'Enter the 6-digit OTP received via SMS.');
      return;
    }
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).verifyPhoneOtp(
            phoneE164: phone,
            token: _otpCtrl.text,
          );
      await ref.read(authSessionProvider.notifier).refreshProfile();
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (Validators.email(_emailCtrl.text) != null) {
      setState(() => _errorMessage = 'Enter your registered email address first.');
      return;
    }
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordResetEmail(_emailCtrl.text);
      setState(() => _statusMessage = 'Password reset link sent to ${_emailCtrl.text.trim()}');
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _googleSignIn() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogleOAuth();
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.apartment_rounded, size: 56, color: theme.colorScheme.primary),
                  const SizedBox(height: 12),
                  Text(
                    'SocietyConnect',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Housing Society Management • India (INR ₹)',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 20),
                  if (!EnvConfig.isSupabaseConfigured)
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Supabase environment variables missing. Launch with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...',
                          style: TextStyle(color: theme.colorScheme.onErrorContainer),
                        ),
                      ),
                    ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: theme.colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_errorMessage!, style: TextStyle(color: theme.colorScheme.onErrorContainer)),
                      ),
                    ),
                  ],
                  if (_statusMessage != null) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: theme.colorScheme.primaryContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(_statusMessage!, style: TextStyle(color: theme.colorScheme.onPrimaryContainer)),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          TabBar(
                            controller: _tabController,
                            tabs: const [
                              Tab(text: 'Email / Gmail'),
                              Tab(text: 'Mobile OTP'),
                            ],
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 330,
                            child: TabBarView(
                              controller: _tabController,
                              children: [
                                Form(
                                  key: _emailFormKey,
                                  child: SingleChildScrollView(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        if (_isSignUp) ...[
                                          TextFormField(
                                            controller: _nameCtrl,
                                            decoration: const InputDecoration(labelText: 'Full Name'),
                                            validator: (v) => Validators.requiredField(v, 'Full name'),
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        TextFormField(
                                          controller: _emailCtrl,
                                          keyboardType: TextInputType.emailAddress,
                                          decoration: const InputDecoration(
                                            labelText: 'Email Address',
                                            prefixIcon: Icon(Icons.email_outlined),
                                          ),
                                          validator: (v) => Validators.email(v),
                                        ),
                                        const SizedBox(height: 12),
                                        TextFormField(
                                          controller: _passwordCtrl,
                                          obscureText: _obscurePassword,
                                          decoration: InputDecoration(
                                            labelText: 'Password',
                                            prefixIcon: const Icon(Icons.lock_outline),
                                            suffixIcon: IconButton(
                                              icon: Icon(_obscurePassword ? Icons.visibility : Icons.visibility_off),
                                              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                            ),
                                          ),
                                          validator: (v) => (v == null || v.length < 6)
                                              ? 'Minimum 6 characters required'
                                              : null,
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          alignment: WrapAlignment.spaceBetween,
                                          crossAxisAlignment: WrapCrossAlignment.center,
                                          children: [
                                            TextButton(
                                              onPressed: _loading ? null : _forgotPassword,
                                              child: const Text('Forgot Password?'),
                                            ),
                                            TextButton(
                                              onPressed: () => setState(() => _isSignUp = !_isSignUp),
                                              child: Text(_isSignUp ? 'Already registered?' : 'Create account'),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        FilledButton(
                                          onPressed: _loading ? null : _submitEmailAuth,
                                          child: _loading
                                              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                              : Text(_isSignUp ? 'Register & Verify Email' : 'Sign In'),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                Form(
                                  key: _phoneFormKey,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      TextFormField(
                                        controller: _phoneCtrl,
                                        keyboardType: TextInputType.phone,
                                        decoration: const InputDecoration(
                                          labelText: 'Indian Mobile Number',
                                          hintText: '+91 98XXXXXXXX',
                                          prefixIcon: Icon(Icons.phone_android),
                                        ),
                                        validator: (v) => Validators.indianMobile(v),
                                      ),
                                      if (_otpSent) ...[
                                        const SizedBox(height: 12),
                                        TextFormField(
                                          controller: _otpCtrl,
                                          keyboardType: TextInputType.number,
                                          decoration: const InputDecoration(
                                            labelText: 'Enter SMS OTP',
                                            prefixIcon: Icon(Icons.sms_outlined),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(height: 16),
                                      FilledButton(
                                        onPressed: _loading ? null : (_otpSent ? _verifyOtp : _sendOtp),
                                        child: Text(_otpSent ? 'Verify OTP & Sign In' : 'Send OTP'),
                                      ),
                                      if (_otpSent)
                                        TextButton(
                                          onPressed: _loading ? null : _sendOtp,
                                          child: const Text('Resend OTP'),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: _loading ? null : _googleSignIn,
                            icon: const Icon(Icons.g_mobiledata, size: 28),
                            label: const Text(
                              'Continue with Google / Gmail',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
