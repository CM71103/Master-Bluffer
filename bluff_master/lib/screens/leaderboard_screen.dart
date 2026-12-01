import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/api_service.dart';
import '../theme.dart';

/// Three tabs backed by MongoDB (through the Node server):
/// leaderboard, my games (with delete) and recent games from everyone.
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        backgroundColor: T.bg,
        appBar: AppBar(
          title: const Text('Leaderboard'),
          bottom: const TabBar(
            indicatorColor: T.accent,
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: T.line,
            labelColor: T.heading,
            unselectedLabelColor: T.muted,
            labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            tabs: [
              Tab(text: 'Top players'),
              Tab(text: 'My games'),
              Tab(text: 'Recent'),
            ],
          ),
        ),
        body: AppBackdrop(
          child: const ResponsiveBody(
            maxWidth: 560,
            child: TabBarView(children: [
              _TopPlayers(),
              _MyGames(),
              _RecentGames(),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Loads a list once, shows spinner / error / empty states, supports refresh.
class _Loader extends StatefulWidget {
  final Future<List<Map<String, dynamic>>> Function() load;
  final String emptyText;
  final Widget Function(
      BuildContext, List<Map<String, dynamic>>, Future<void> Function()) builder;
  const _Loader(
      {required this.load, required this.emptyText, required this.builder});

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<List<Map<String, dynamic>>> _future = widget.load();

  Future<void> _refresh() async {
    setState(() => _future = widget.load());
    await _future.catchError((_) => <Map<String, dynamic>>[]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const _ListSkeleton();
        }
        if (snap.hasError) {
          return _EmptyState(
            icon: Icons.cloud_off_outlined,
            title: 'Could not reach the server',
            detail: 'The match records live in MongoDB behind the Node API. '
                'Check the connection and retry.',
            action: TextButton(
              onPressed: _refresh,
              child: const Text('Retry'),
            ),
          );
        }
        final items = snap.data ?? [];
        if (items.isEmpty) {
          return RefreshIndicator(
            onRefresh: _refresh,
            color: T.accent,
            backgroundColor: T.surface,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                SizedBox(
                  height: 320,
                  child: _EmptyState(
                    icon: Icons.leaderboard_outlined,
                    title: 'Nothing here yet',
                    detail: widget.emptyText,
                  ),
                ),
              ],
            ),
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          color: T.accent,
          backgroundColor: T.surface,
          child: widget.builder(context, items, _refresh),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.detail,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(S.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 34, color: T.muted),
            const SizedBox(height: S.lg),
            Text(title,
                textAlign: TextAlign.center,
                style: Type.title.copyWith(fontSize: 18)),
            const SizedBox(height: S.sm),
            Text(detail,
                textAlign: TextAlign.center, style: Type.caption),
            if (action != null) ...[const SizedBox(height: S.sm), action!],
          ],
        ),
      ),
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
      children: List.generate(
        5,
        (_) => Container(
          height: 66,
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

String _date(dynamic iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.day} ${months[d.month - 1]} · ${two(d.hour)}:${two(d.minute)}';
}

class _TopPlayers extends StatelessWidget {
  const _TopPlayers();

  @override
  Widget build(BuildContext context) {
    final me = FirebaseAuth.instance.currentUser?.uid;
    return _Loader(
      load: ApiService.instance.leaderboard,
      emptyText: 'Play a round and the standings start here.',
      builder: (context, items, _) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final p = items[i];
          final isMe = p['uid'] == me;
          final rank = i + 1;
          final wins = p['wins'] ?? 0;
          final medalTone = rank == 1
              ? T.accent
              : rank == 2
                  ? T.text
                  : rank == 3
                      ? T.muted
                      : T.line;
          return Padding(
            padding: const EdgeInsets.only(bottom: S.sm),
            child: SurfaceCard(
              padding: const EdgeInsets.symmetric(
                  horizontal: S.md, vertical: S.md),
              color: isMe ? T.surfaceHigh : T.surface,
              borderColor: isMe ? T.accent.withValues(alpha: 0.4) : T.line,
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: medalTone.withValues(alpha: rank <= 3 ? 0.16 : 0.0),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: rank <= 3
                            ? medalTone.withValues(alpha: 0.6)
                            : T.line,
                      ),
                    ),
                    child: Text(
                      '$rank',
                      style: Type.numeral.copyWith(
                        fontSize: 15,
                        color: rank <= 3 ? medalTone : T.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: S.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${p['name'] ?? 'Player'}${isMe ? ' (you)' : ''}',
                          style: Type.body.copyWith(
                            color: T.heading,
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text('${p['played'] ?? 0} games played',
                            style: Type.caption),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text('$wins',
                          style: Type.numeral.copyWith(
                              fontSize: 20, color: T.accent)),
                      Text('wins', style: Type.caption.copyWith(fontSize: 11)),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MyGames extends StatelessWidget {
  const _MyGames();

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    return _Loader(
      load: () => ApiService.instance.myHistory(uid),
      emptyText: 'Finish a game and it is saved to your history here.',
      builder: (context, items, refresh) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final g = items[i];
          final won = g['won'] == true;
          final wasImp = g['wasImposter'] == true;
          return Padding(
            padding: const EdgeInsets.only(bottom: S.sm),
            child: SurfaceCard(
              padding:
                  const EdgeInsets.fromLTRB(S.md, S.md, S.sm, S.md),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 42,
                    decoration: BoxDecoration(
                      color: won ? T.success : T.danger,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: S.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(won ? 'Won' : 'Lost',
                                style: Type.body.copyWith(
                                  color: won ? T.success : T.danger,
                                  fontWeight: FontWeight.w700,
                                )),
                            const SizedBox(width: S.sm),
                            Pill(wasImp ? 'Imposter' : 'Team',
                                tone: wasImp ? T.danger : T.muted),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Room ${g['roomCode']}  ·  ${g['teamWord'] ?? '?'}  ·  ${_date(g['playedAt'])}',
                          style: Type.caption,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete this game',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    onPressed: () async {
                      try {
                        await ApiService.instance.deleteGame(g['id'], uid);
                        await refresh();
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text('Could not delete that game.')),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RecentGames extends StatelessWidget {
  const _RecentGames();

  @override
  Widget build(BuildContext context) {
    return _Loader(
      load: ApiService.instance.recentGames,
      emptyText: 'No games have been played on this server yet.',
      builder: (context, items, _) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final g = items[i];
          final team = g['winner'] == 'team';
          return Padding(
            padding: const EdgeInsets.only(bottom: S.sm),
            child: SurfaceCard(
              padding: const EdgeInsets.all(S.md),
              child: Row(
                children: [
                  PlayerAvatar('${g['imposterName'] ?? '?'}',
                      tone: team ? T.success : T.danger, size: 38),
                  const SizedBox(width: S.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          team ? 'Team caught the imposter' : 'Imposter escaped',
                          style: Type.body.copyWith(
                            color: team ? T.success : T.danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${g['imposterName'] ?? '?'} · ${g['playerCount'] ?? '?'} players · ${_date(g['playedAt'])}',
                          style: Type.caption,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
