import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme/app_tokens.dart';
import '../../utils/haptics.dart';
import '../../viewmodels/auth_viewmodel.dart';
import 'widgets/auth_card_shell.dart';

class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _otpController = TextEditingController();
  bool _codeSent = false;

  @override
  void dispose() {
    _emailController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_codeSent && !(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    AppHaptics.mediumImpact(context);

    final email = _emailController.text.trim();
    final authViewModel = Provider.of<AuthViewModel>(context, listen: false);
    final success = await authViewModel.sendResetPasswordLink(email);

    if (!mounted) return;
    if (success) {
      setState(() => _codeSent = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('OTP sent! Please check your email inbox.'),
        ),
      );
    } else if (authViewModel.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(authViewModel.errorMessage!)),
      );
    }
  }

  Future<void> _verifyCode() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    FocusManager.instance.primaryFocus?.unfocus();
    AppHaptics.mediumImpact(context);

    final email = _emailController.text.trim();
    final code = _otpController.text.trim();
    final authViewModel = Provider.of<AuthViewModel>(context, listen: false);
    final success = await authViewModel.verifyRecoveryOtp(
      email: email,
      token: code,
    );

    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('OTP verified successfully!')),
      );
      Navigator.of(context).pop();
    } else if (authViewModel.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(authViewModel.errorMessage!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;

    return AuthCardShell(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            AppHaptics.lightImpact(context);
            Navigator.of(context).pop();
          },
        ),
      ),
      icon: Icon(
        _codeSent ? Icons.mark_email_read_outlined : Icons.lock_reset_rounded,
        size: 36,
        color: primary,
      ),
      title: _codeSent ? 'Verify OTP' : 'Reset Password',
      subtitle: _codeSent
          ? 'Enter the 6-digit code sent to your email address.'
          : "We'll send a 6-digit recovery code to your email.",
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _emailController,
              maxLength: 254,
              enabled: !_codeSent,
              maxLengthEnforcement: MaxLengthEnforcement.enforced,
              keyboardType: TextInputType.emailAddress,
              textInputAction: _codeSent
                  ? TextInputAction.next
                  : TextInputAction.done,
              onFieldSubmitted: (_) {
                if (!_codeSent) _sendCode();
              },
              validator: (v) {
                final text = (v ?? '').trim();
                if (text.isEmpty) return 'Please enter your email address';
                if (!text.contains('@')) return 'Enter a valid email address';
                return null;
              },
              decoration: InputDecoration(
                labelText: 'Email',
                prefixIcon: const Icon(Icons.mail_outline_rounded, size: 21),
                counterText: '',
                filled: true,
                fillColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : theme.colorScheme.surfaceContainerHighest.withValues(
                        alpha: 0.4,
                      ),
                border: OutlineInputBorder(
                  borderRadius: AppRadii.mdBorder,
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
              ),
              style: const TextStyle(fontSize: 15),
            ),
            if (_codeSent) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _otpController,
                maxLength: 6,
                autofocus: true,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _verifyCode(),
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                validator: (v) {
                  final text = (v ?? '').trim();
                  if (text.length != 6) return 'Enter the 6-digit OTP code';
                  return null;
                },
                decoration: InputDecoration(
                  labelText: '6-Digit OTP',
                  counterText: '',
                  filled: true,
                  fillColor: isDark
                      ? Colors.white.withValues(alpha: 0.05)
                      : theme.colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.4,
                        ),
                  border: OutlineInputBorder(
                    borderRadius: AppRadii.mdBorder,
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 16,
                  ),
                ),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 10,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
            const SizedBox(height: 24),
            Consumer<AuthViewModel>(
              builder: (context, authState, _) {
                if (authState.isLoading) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LoadingIndicator(),
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        onPressed: _codeSent ? _verifyCode : _sendCode,
                        style: FilledButton.styleFrom(
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadii.mdBorder,
                          ),
                        ),
                        child: Text(
                          _codeSent ? 'Verify Code' : 'Send Code',
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    if (_codeSent) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: _sendCode,
                        child: const Text('Resend Code'),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
