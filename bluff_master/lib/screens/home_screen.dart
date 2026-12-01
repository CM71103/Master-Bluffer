import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/socket_service.dart';
import '../theme.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _logout(BuildContext context) async {
    SocketService.instance.disconnect();
    await FirebaseAuth.instance.signOut();
    // AuthGate (the root route) now shows the Login screen. Clear any
    // screens still on top so the user cannot go "back" into the app.
    if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isGuest = user?.isAnonymous ?? true;
    final name = isGuest
        ? 'Guest'
        : (user?.displayName?.isNotEmpty == true
            ? user!.displayName!
            : (user?.email ?? 'Player'));
    final firstName = name.split(RegExp(r'[@\s]')).first;

    return Scaffold(
      backgroundColor: T.bg,
      body: AppBackdrop(
        child: SafeArea(
          child: ResponsiveBody(
            maxWidth: 520,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
              children: [
                Row(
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
                    const Spacer(),
                    TextButton(
                      onPressed: () => _logout(context),
                      child: const Text('Sign out'),
                    ),
                  ],
                ),
                const SizedBox(height: S.xxl),
                Eyebrow(isGuest ? 'Guest table' : 'Signed in'),
                const SizedBox(height: S.md),
                Text('Your table is\nwaiting, $firstName.',
                    style: Type.display),
                const SizedBox(height: S.lg),
                Text(
                  'One impostor hides among your friends. Start a room and read '
                  'the code out loud, or slide into a friend\'s table.',
                  style: Type.body.copyWith(color: T.muted),
                ),
                const SizedBox(height: S.xxl),
                _ActionCard(
                  eyebrow: 'Host',
                  title: 'Create a room',
                  detail:
                      'Pick the word category and rounds. You control the start.',
                  icon: Icons.add_circle_outline,
                  primary: true,
                  onTap: () => Navigator.pushNamed(context, '/lobby'),
                ),
                const SizedBox(height: S.md),
                _ActionCard(
                  eyebrow: 'Player',
                  title: 'Join with a code',
                  detail: 'Six letters from the host gets you a seat.',
                  icon: Icons.keyboard_alt_outlined,
                  onTap: () => Navigator.pushNamed(context, '/lobby'),
                ),
                const SizedBox(height: S.xxl),
                const Eyebrow('Your record', color: T.muted),
                const SizedBox(height: S.sm),
                SurfaceCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      _LinkRow(
                        icon: Icons.insights_outlined,
                        label: 'Stats & match history',
                        detail: 'Wins, imposter streaks, every game',
                        onTap: () => Navigator.pushNamed(context, '/profile'),
                      ),
                      const Divider(),
                      _LinkRow(
                        icon: Icons.leaderboard_outlined,
                        label: 'Leaderboard',
                        detail: 'Top tables and highest scores',
                        onTap: () =>
                            Navigator.pushNamed(context, '/leaderboard'),
                      ),
                    ],
                  ),
                ),
                if (isGuest) ...[
                  const SizedBox(height: S.lg),
                  InlineNote(
                    'You are playing as a guest. Sign in with Google to keep '
                    'your record when you change phones.',
                    tone: T.accent,
                    icon: Icons.info_outline,
                  ),
                ],
                if (user?.email != null && !isGuest) ...[
                  const SizedBox(height: S.lg),
                  Row(
                    children: [
                      const Icon(Icons.account_circle_outlined, size: 16),
                      const SizedBox(width: S.sm),
                      Expanded(
                        child: Text(
                          user!.email!,
                          style: Type.caption,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final String eyebrow;
  final String title;
  final String detail;
  final IconData icon;
  final bool primary;
  final VoidCallback onTap;

  const _ActionCard({
    required this.eyebrow,
    required this.title,
    required this.detail,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });

  @override
  Widget build(BuildContext context) {
    final bg = primary ? T.accent : T.surface;
    final fg = primary ? T.onAccent : T.heading;
    final sub = primary ? T.onAccent.withValues(alpha: 0.72) : T.muted;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(R.sm),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(S.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(R.sm),
            border: primary ? null : Border.all(color: T.line),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      eyebrow.toUpperCase(),
                      style: Type.eyebrow.copyWith(
                        color: primary
                            ? T.onAccent.withValues(alpha: 0.7)
                            : T.accent,
                      ),
                    ),
                    const SizedBox(height: S.sm),
                    Text(title,
                        style: Type.title.copyWith(fontSize: 21, color: fg)),
                    const SizedBox(height: S.xs),
                    Text(detail, style: Type.caption.copyWith(color: sub)),
                  ],
                ),
              ),
              const SizedBox(width: S.md),
              Icon(icon, size: 26, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String detail;
  final VoidCallback onTap;

  const _LinkRow({
    required this.icon,
    required this.label,
    required this.detail,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      minVerticalPadding: S.md,
      contentPadding:
          const EdgeInsets.symmetric(horizontal: S.lg, vertical: S.xs),
      leading: Icon(icon, size: 22, color: T.accent),
      title: Text(label,
          style: Type.body.copyWith(
            color: T.heading,
            fontWeight: FontWeight.w600,
          )),
      subtitle: Text(detail, style: Type.caption),
      trailing: const Icon(Icons.chevron_right, size: 20),
    );
  }
}
