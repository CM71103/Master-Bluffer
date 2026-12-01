import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/firestore_service.dart';
import '../theme.dart';

/// Stats and saved game history, read live from Firestore.
/// Swiping a history entry (or tapping the bin) cancels/deletes it.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final name = user?.isAnonymous == true
        ? 'Guest'
        : (user?.displayName?.isNotEmpty == true
            ? user!.displayName!
            : (user?.email ?? 'Player'));
    final fs = FirestoreService.instance;

    return Scaffold(
      backgroundColor: T.bg,
      appBar: AppBar(title: const Text('Your record')),
      body: AppBackdrop(
        child: ResponsiveBody(
          maxWidth: 520,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(S.xl, S.sm, S.xl, S.xxl),
            children: [
              Row(
                children: [
                  PlayerAvatar(name, size: 56),
                  const SizedBox(width: S.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(user?.isAnonymous == true
                            ? 'Guest account'
                            : 'Signed in'),
                        const SizedBox(height: S.xs),
                        Text(
                          name,
                          style: Type.headline.copyWith(fontSize: 23),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: S.xl),
              StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                stream: fs.statsStream(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const InlineNote(
                      'Could not load your stats. Check the Firestore rules and connection, then pull to retry.',
                    );
                  }
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const _StatsSkeleton();
                  }
                  final d = snap.data?.data() ?? {};
                  final played = (d['gamesPlayed'] ?? 0) as int;
                  final wins = (d['wins'] ?? 0) as int;
                  final imp = (d['imposterWins'] ?? 0) as int;
                  final rate = played == 0 ? 0 : (wins * 100 / played).round();
                  return Row(
                    children: [
                      Expanded(
                        child: _StatTile(
                          label: 'Played',
                          value: '$played',
                          detail: 'games',
                          tone: T.heading,
                        ),
                      ),
                      const SizedBox(width: S.sm),
                      Expanded(
                        child: _StatTile(
                          label: 'Win rate',
                          value: '$rate%',
                          detail: '$wins wins',
                          tone: T.accent,
                        ),
                      ),
                      const SizedBox(width: S.sm),
                      Expanded(
                        child: _StatTile(
                          label: 'As imposter',
                          value: '$imp',
                          detail: 'wins',
                          tone: T.danger,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: S.xxl),
              const Eyebrow('Match history', color: T.muted),
              const SizedBox(height: S.sm),
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: fs.historyStream(),
                builder: (context, snap) {
                  if (snap.hasError) {
                    return const InlineNote('Could not load your history.');
                  }
                  if (!snap.hasData) {
                    return const _HistorySkeleton();
                  }
                  final docs = snap.data!.docs;
                  if (docs.isEmpty) {
                    return SurfaceCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: S.lg,
                        vertical: S.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('No games on record yet',
                              style: Type.title.copyWith(fontSize: 17)),
                          const SizedBox(height: S.xs),
                          Text(
                            'Finish one round and the reveal lands here with the words and the winner.',
                            style: Type.caption,
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: List.generate(docs.length, (i) {
                      final doc = docs[i];
                      final g = doc.data();
                      final won = g['won'] == true;
                      final wasImp = g['wasImposter'] == true;
                      final ts = (g['playedAt'] as Timestamp?)?.toDate();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: S.sm),
                        child: Dismissible(
                          key: ValueKey(doc.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: S.xl),
                            decoration: BoxDecoration(
                              color: T.dangerSoft,
                              borderRadius: BorderRadius.circular(R.sm),
                              border: Border.all(color: T.danger),
                            ),
                            child: const Icon(Icons.delete_outline,
                                color: T.danger),
                          ),
                          onDismissed: (_) => fs.deleteGame(doc.id),
                          child: SurfaceCard(
                            padding: const EdgeInsets.fromLTRB(
                                S.md, S.md, S.sm, S.md),
                            child: Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: won ? T.success : T.danger,
                                    borderRadius:
                                        BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: S.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            won ? 'Won' : 'Lost',
                                            style: Type.body.copyWith(
                                              color: won
                                                  ? T.success
                                                  : T.danger,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(width: S.sm),
                                          Pill(
                                            wasImp ? 'Imposter' : 'Team',
                                            tone: wasImp
                                                ? T.danger
                                                : T.muted,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Room ${g['roomCode']}  ·  '
                                        '${g['teamWord'] ?? '?'}',
                                        style: Type.caption,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      if (ts != null)
                                        Text(_fmt(ts), style: Type.caption),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete this game',
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20),
                                  onPressed: () => fs.deleteGame(doc.id),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _fmt(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]} ${d.year} · ${two(d.hour)}:${two(d.minute)}';
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final String detail;
  final Color tone;
  const _StatTile({
    required this.label,
    required this.value,
    required this.detail,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(S.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: Type.eyebrow.copyWith(color: T.muted, fontSize: 9.5)),
          const SizedBox(height: S.sm),
          Text(value,
              style: Type.numeral.copyWith(fontSize: 26, color: tone)),
          Text(detail, style: Type.caption.copyWith(fontSize: 11)),
        ],
      ),
    );
  }
}

class _StatsSkeleton extends StatelessWidget {
  const _StatsSkeleton();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(
        3,
        (i) => Expanded(
          child: Padding(
            padding: EdgeInsets.only(right: i == 2 ? 0 : S.sm),
            child: Container(
              height: 92,
              decoration: BoxDecoration(
                color: T.surface,
                borderRadius: BorderRadius.circular(R.sm),
                border: Border.all(color: T.line),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        3,
        (_) => Container(
          height: 72,
          margin: const EdgeInsets.only(bottom: S.sm),
          decoration: BoxDecoration(
            color: T.surface,
            borderRadius: BorderRadius.circular(R.sm),
            border: Border.all(color: T.line),
          ),
        ),
      ),
    );
  }
}
