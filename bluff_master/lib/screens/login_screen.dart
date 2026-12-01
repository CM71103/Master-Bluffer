import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../theme.dart';

/// The web OAuth client of project bluff-master-61e30. Google Sign-In on
/// Android returns an idToken only when it is asked for through this client.
const String _googleWebClientId =
    '883473585633-6keu98g7hsb9cm1qeqvl76puf12gl423.apps.googleusercontent.com';

/// Shown when the build's signing certificate is not the one registered in
/// Firebase, which is what makes Google sign-in fail on a sideloaded APK.
const String _signingFingerprintHelp =
    'This build is signed with certificate SHA-1\n7E:09:10:69:66:22:9A:53:BC:20:FA:21:B5:98:29:F4:77:B5:3D:A3.\n'
    'Add that fingerprint to the Android app in Firebase Console → Project '
    'settings → Your apps. Guest play and email sign-in work right now.';

class _GoogleSetupException implements Exception {
  final String message;
  const _GoogleSetupException(this.message);
  @override
  String toString() => message;
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _busy = false;
  bool _showEmail = false;
  bool _isRegister = false;
  bool _obscure = true;
  String? _error;
  bool _configHelp = false;

  bool get _firebaseReady {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // Auth actions
  // ---------------------------------------------------------------------------

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() {
      _busy = true;
      _error = null;
      _configHelp = false;
    });
    try {
      if (!_firebaseReady) {
        throw const _GoogleSetupException(
          'Sign-in is unavailable: Firebase did not start on this device.',
        );
      }
      await action();
    } catch (e) {
      if (!mounted) return;
      final fingerprint = _isFingerprintFailure(e);
      setState(() {
        _error = _friendlyError(e);
        _configHelp = fingerprint;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithGoogle() => _run(() async {
        if (kIsWeb) {
          await _googleOnWeb();
          return;
        }
        try {
          await _googleOnDevice();
        } on _GoogleSetupException {
          // The Android client for this signing certificate is missing, so the
          // native picker cannot issue a token. The browser flow does not
          // depend on the certificate: use it as the fallback.
          await _googleInBrowser();
        }
      });

  Future<void> _googleOnWeb() async {
    try {
      await _auth.signInWithPopup(GoogleAuthProvider());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'popup-blocked' ||
          e.code == 'operation-not-supported-in-this-environment' ||
          e.code == 'cancelled-popup-request') {
        await _auth.signInWithRedirect(GoogleAuthProvider());
        return;
      }
      rethrow;
    }
  }

  Future<void> _googleOnDevice() async {
    final GoogleSignInAccount? account;
    try {
      account = await GoogleSignIn(
        serverClientId: _googleWebClientId,
        scopes: const ['email', 'profile'],
      ).signIn();
    } on PlatformException catch (e) {
      // 10 / DEVELOPER_ERROR: package + certificate pair not registered.
      if (_isFingerprintFailure(e)) {
        throw _GoogleSetupException(
          'Google sign-in is not configured for this app build.',
        );
      }
      rethrow;
    }
    if (account == null) return; // player closed the picker

    final auth = await account.authentication;
    if (auth.idToken == null) {
      throw const _GoogleSetupException(
        'Google did not return an ID token for this build.',
      );
    }
    await _auth.signInWithCredential(
      GoogleAuthProvider.credential(
        accessToken: auth.accessToken,
        idToken: auth.idToken,
      ),
    );
  }

  /// Opens Google consent in the system browser through Firebase's own
  /// handler, which needs no certificate fingerprint.
  Future<void> _googleInBrowser() async {
    try {
      await _auth.signInWithProvider(OAuthProvider('google.com'));
    } catch (e) {
      throw _GoogleSetupException(
        'Google sign-in is not configured for this build: ${_friendlyError(e)}',
      );
    }
  }

  void _signInAnonymously() => _run(() async {
        await _auth.signInAnonymously();
      });

  Future<void> _submitEmail() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    await _run(() async {
      final email = _emailCtrl.text.trim();
      final password = _passwordCtrl.text;
      if (_isRegister) {
        final cred = await _auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        final name = _nameCtrl.text.trim();
        if (name.isNotEmpty) await cred.user?.updateDisplayName(name);
      } else {
        await _auth.signInWithEmailAndPassword(email: email, password: password);
      }
    });
  }

  Future<void> _forgotPassword() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter your email address first, then tap reset.');
      return;
    }
    await _run(() async {
      if (!_firebaseReady) return;
      await _auth.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reset link sent to $email')),
      );
    });
  }

  // ---------------------------------------------------------------------------
  // Error copy
  // ---------------------------------------------------------------------------

  bool _isFingerprintFailure(Object e) {
    if (e is _GoogleSetupException) {
      return e.message.toLowerCase().contains('not configured') ||
          e.message.toLowerCase().contains('id token');
    }
    if (e is PlatformException) {
      final text = '${e.code} ${e.message ?? ''}';
      return text.contains('sign_in_failed') &&
          (text.contains('10:') || text.contains('DEVELOPER_ERROR'));
    }
    if (e is FirebaseAuthException) {
      return e.code == 'missing-id-token' ||
          e.code == 'invalid-credential' ||
          e.code == 'internal-error';
    }
    return false;
  }

  // Turns Firebase / plugin errors into a sentence a player can act on.
  String _friendlyError(Object e) {
    if (e is _GoogleSetupException) return e.message;
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-email':
          return 'That email address does not look right.';
        case 'user-disabled':
          return 'This account has been disabled.';
        case 'user-not-found':
          return 'No account uses that email yet. Create one below.';
        case 'wrong-password':
        case 'invalid-credential':
          return 'Email or password is incorrect.';
        case 'email-already-in-use':
          return 'That email already has an account. Sign in instead.';
        case 'weak-password':
          return 'Use at least 6 characters for the password.';
        case 'too-many-requests':
          return 'Too many attempts. Wait a minute, then try again.';
        case 'network-request-failed':
          return 'No connection to the sign-in service. Check your network.';
        case 'popup-closed-by-user':
          return 'The Google window was closed before finishing.';
        case 'unauthorized-domain':
          return 'This domain is not authorised in Firebase Authentication.';
        case 'operation-not-allowed':
          return 'This sign-in method is switched off in Firebase Authentication.';
        default:
          return e.message ?? 'Sign-in failed (${e.code}).';
      }
    }
    if (e is PlatformException) {
      if (_isFingerprintFailure(e)) {
        return 'Google sign-in is not configured for this build.';
      }
      return e.message ?? 'Sign-in failed on this device.';
    }
    return e.toString().replaceFirst('Exception: ', '');
  }

  // ---------------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.bg,
      body: AppBackdrop(
        child: SafeArea(
          child: ResponsiveBody(
            maxWidth: 440,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(S.xl, S.xl, S.xl, S.xxl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Wordmark(),
                  const SizedBox(height: S.huge),
                  const Eyebrow('Social deduction · 4–10 players'),
                  const SizedBox(height: S.md),
                  const Text(
                    'Everyone gets a word.\nOne of them is a bluff.',
                    style: Type.display,
                  ),
                  const SizedBox(height: S.lg),
                  Text(
                    'Bluff Master hides a single impostor among your friends. '
                    'Read your clue, listen for the odd one out, and vote before '
                    'the timer runs out.',
                    style: Type.body.copyWith(color: T.muted),
                  ),
                  const SizedBox(height: S.xxl),
                  _HowItWorks(),
                  const SizedBox(height: S.xxl),
                  if (_error != null) ...[
                    InlineNote(_error!),
                    const SizedBox(height: S.sm),
                    if (_configHelp)
                      Text(
                        _signingFingerprintHelp,
                        style: Type.caption.copyWith(
                          fontSize: 11.5,
                          height: 1.45,
                          color: T.muted,
                        ),
                      ),
                    const SizedBox(height: S.lg),
                  ],
                  _GoogleButton(busy: _busy, onPressed: _signInWithGoogle),
                  const SizedBox(height: S.md),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _signInAnonymously,
                    icon: const Icon(Icons.person_outline, size: 20),
                    label: const Text('Play as a guest'),
                  ),
                  const SizedBox(height: S.xl),
                  if (!_showEmail)
                    Center(
                      child: TextButton(
                        onPressed: _busy
                            ? null
                            : () => setState(() => _showEmail = true),
                        child: const Text('Use email instead'),
                      ),
                    )
                  else
                    _EmailForm(
                      formKey: _formKey,
                      nameCtrl: _nameCtrl,
                      emailCtrl: _emailCtrl,
                      passwordCtrl: _passwordCtrl,
                      isRegister: _isRegister,
                      obscure: _obscure,
                      busy: _busy,
                      onSubmit: _submitEmail,
                      onForgot: _forgotPassword,
                      onToggleMode: () => setState(() {
                        _isRegister = !_isRegister;
                        _error = null;
                      }),
                      onToggleObscure: () =>
                          setState(() => _obscure = !_obscure),
                    ),
                  const SizedBox(height: S.xxl),
                  Center(
                    child: Text(
                      'One phone each · ten minutes a round',
                      style: Type.caption.copyWith(color: T.muted),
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

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: T.accent,
            borderRadius: BorderRadius.circular(6),
          ),
          child: const Text(
            'B',
            style: TextStyle(
              color: T.onAccent,
              fontWeight: FontWeight.w900,
              fontSize: 15,
              height: 1.1,
            ),
          ),
        ),
        const SizedBox(width: S.md),
        const Text(
          'BLUFF MASTER',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 2.6,
            color: T.heading,
          ),
        ),
      ],
    );
  }
}

class _HowItWorks extends StatelessWidget {
  static const _steps = [
    ('01', 'Start a private room and share one six-letter code.'),
    ('02', 'Read your clue out loud. One player is bluffing.'),
    ('03', 'Vote before the timer ends and see the full reveal.'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Divider(),
        for (final step in _steps) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: S.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.$1,
                  style: Type.caption.copyWith(
                    color: T.accent,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(width: S.lg),
                Expanded(child: Text(step.$2, style: Type.caption.copyWith(color: T.text))),
              ],
            ),
          ),
          const Divider(),
        ],
      ],
    );
  }
}

class _GoogleButton extends StatelessWidget {
  final bool busy;
  final VoidCallback onPressed;
  const _GoogleButton({required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: busy ? null : onPressed,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: T.onAccent,
              ),
            )
          else
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/google-logo.jpg',
                  width: 16,
                  height: 16,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Text(
                    'G',
                    style: TextStyle(
                      color: Color(0xFF4285F4),
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: S.md),
          Text(busy ? 'Signing in…' : 'Continue with Google'),
        ],
      ),
    );
  }
}

class _EmailForm extends StatelessWidget {
  final GlobalKey<FormState> formKey;
  final TextEditingController nameCtrl;
  final TextEditingController emailCtrl;
  final TextEditingController passwordCtrl;
  final bool isRegister;
  final bool obscure;
  final bool busy;
  final VoidCallback onSubmit;
  final VoidCallback onForgot;
  final VoidCallback onToggleMode;
  final VoidCallback onToggleObscure;

  const _EmailForm({
    required this.formKey,
    required this.nameCtrl,
    required this.emailCtrl,
    required this.passwordCtrl,
    required this.isRegister,
    required this.obscure,
    required this.busy,
    required this.onSubmit,
    required this.onForgot,
    required this.onToggleMode,
    required this.onToggleObscure,
  });

  @override
  Widget build(BuildContext context) {
    return Form(
      key: formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isRegister) ...[
            TextFormField(
              controller: nameCtrl,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Display name',
                hintText: 'How friends see you',
              ),
            ),
            const SizedBox(height: S.md),
          ],
          TextFormField(
            controller: emailCtrl,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email',
              hintText: 'you@example.com',
            ),
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return 'Enter your email';
              if (!value.contains('@') || !value.contains('.')) {
                return 'That email is missing something';
              }
              return null;
            },
          ),
          const SizedBox(height: S.md),
          TextFormField(
            controller: passwordCtrl,
            obscureText: obscure,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.password],
            onFieldSubmitted: (_) => onSubmit(),
            decoration: InputDecoration(
              labelText: 'Password',
              hintText: 'At least 6 characters',
              suffixIcon: IconButton(
                tooltip: obscure ? 'Show password' : 'Hide password',
                onPressed: onToggleObscure,
                icon: Icon(
                  obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20,
                ),
              ),
            ),
            validator: (v) =>
                (v ?? '').length < 6 ? 'Use at least 6 characters' : null,
          ),
          const SizedBox(height: S.lg),
          FilledButton(
            onPressed: busy ? null : onSubmit,
            child: Text(isRegister ? 'Create account' : 'Sign in with email'),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: busy ? null : onToggleMode,
                child: Text(isRegister ? 'I have an account' : 'Create an account'),
              ),
              if (!isRegister)
                TextButton(
                  onPressed: busy ? null : onForgot,
                  child: const Text('Reset password'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
