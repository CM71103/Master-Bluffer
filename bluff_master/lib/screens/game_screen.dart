import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/socket_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../theme.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({super.key});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final SocketService _socket = SocketService.instance;
  final TextEditingController _clueController = TextEditingController();

  String _phase = 'word-reveal';
  String? _myWord;
  bool? _isImposter;
  int _timer = 0;
  int _timerMax = 60;
  List<dynamic> _clues = [];
  List<dynamic> _players = [];
  bool _hasVoted = false;
  bool _hasClued = false;
  bool _sendingClue = false;
  String? _clueError;
  Map? _result;
  int _currentRound = 1;
  int _totalRounds = 1;
  Map? _gameOver;

  @override
  void initState() {
    super.initState();
    _socket.connect();
    _setupListeners();
    final saved = SocketService.instance.currentPlayers;
    if (saved != null) _players = saved;
    final role = SocketService.instance.lastRole;
    if (role != null) {
      _myWord = role['word'];
      _isImposter = role['isImposter'];
    }
  }

  void _setupListeners() {
    _socket.onRoleAssigned((data) {
      if (!mounted) return;
      setState(() {
        _myWord = data['word'];
        _isImposter = data['isImposter'];
      });
    });

    _socket.onPhaseChange((data) {
      if (!mounted) return;
      setState(() {
        _phase = data['phase'];
        if (data['timer'] != null) {
          _timer = data['timer'];
          _timerMax = _timer > 0 ? _timer : 1;
        }
        if (data['currentRound'] != null) _currentRound = data['currentRound'];
        if (data['totalRounds'] != null) _totalRounds = data['totalRounds'];
        if (data['phase'] == 'word-reveal') {
          // A fresh round is starting: drop everything from the previous one.
          _result = null;
          _gameOver = null;
          _saved = false;
          _clues = [];
          _hasClued = false;
          _hasVoted = false;
        }
        if (data['phase'] == 'clue') {
          _clueController.clear();
          _hasClued = false;
          _sendingClue = false;
          _clueError = null;
        }
        if (data['phase'] == 'voting') _hasVoted = false;
      });
    });

    _socket.onClueSubmitted((data) {
      if (!mounted) return;
      setState(() {
        _clues = data;
        if (data.any((clue) =>
            clue['playerId'] == _socket.playerId &&
            clue['round'] == _currentRound)) {
          _hasClued = true;
          _clueError = null;
          _clueController.clear();
        }
      });
    });

    _socket.onTimerTick((data) {
      if (!mounted) return;
      setState(() => _timer = data);
    });

    _socket.onVotesUpdated((data) {
      if (!mounted) return;
      setState(() => _hasVoted = data['hasVoted'] == true);
    });

    _socket.onRoundResults((data) {
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _result = data;
        _phase = 'results';
        if (data['currentRound'] != null) _currentRound = data['currentRound'];
        if (data['totalRounds'] != null) _totalRounds = data['totalRounds'];
      });
      _onResults(data);
    });

    _socket.onRoomReset((data) {
      if (!mounted) return;
      setState(() {
        _myWord = null;
        _isImposter = null;
        _clues = [];
        _result = null;
        _gameOver = null;
        _hasClued = false;
        _hasVoted = false;
        _players = data['players'] as List;
        _currentRound = data['currentRound'] ?? 1;
        _totalRounds = data['totalRounds'] ?? 1;
      });
      if (Navigator.canPop(context)) Navigator.pop(context);
    });

    _socket.onGameOver((data) {
      if (!mounted) return;
      setState(() {
        _gameOver = data;
        _phase = 'game-over';
      });
    });

    _socket.onPlayersUpdated((data) {
      if (!mounted) return;
      setState(() => _players = data);
    });
  }

  bool _saved = false;

  // Saves the finished game to Firebase and shows a device notification.
  void _onResults(Map data) {
    if (_saved) return;
    _saved = true;
    final teamWon = data['winner'] == 'team';
    final won = _isImposter == true ? !teamWon : teamWon;
    FirestoreService.instance
        .saveGameResult(
          roomCode: SocketService.instance.roomCode ?? '',
          wasImposter: _isImposter == true,
          won: won,
          imposterName: (data['imposterName'] ?? '').toString(),
          teamWord: (data['teamWord'] ?? '').toString(),
          imposterWord: (data['imposterWord'] ?? '').toString(),
        )
        .catchError((Object error) {
      debugPrint('Could not save game history to Firestore: $error');
    });
    NotificationService.instance.show(
      won ? 'You won!' : 'You lost',
      teamWon ? 'The team caught the imposter.' : 'The imposter got away.',
    );
  }

  Future<void> _submitClue() async {
    final clue = _clueController.text.trim();
    if (clue.isEmpty || _hasClued || _sendingClue || _phase != 'clue') return;
    final round = _currentRound;
    HapticFeedback.selectionClick();
    setState(() {
      _sendingClue = true;
      _clueError = null;
    });
    final response = await _socket.submitClue(clue);
    if (!mounted || _phase != 'clue' || _currentRound != round) return;
    setState(() {
      _sendingClue = false;
      if (response['ok'] == true) {
        _hasClued = true;
        _clueController.clear();
        if (response['clues'] is List) _clues = response['clues'] as List;
      } else if (!_hasClued) {
        _clueError = (response['message'] ?? 'Clue was not sent').toString();
      }
    });
  }

  void _submitVote(String playerid) {
    if (_hasVoted) return;
    HapticFeedback.selectionClick();
    _hasVoted = true;
    _socket.submitVote(playerid);
  }

  @override
  void dispose() {
    _clueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.bg,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(_appBarTitle()),
        actions: [
          if (_isImposter != null)
            Padding(
              padding: const EdgeInsets.only(right: S.lg),
              child: Center(
                child: Pill(
                  _isImposter == true ? 'Imposter' : 'Team',
                  tone: _isImposter == true ? T.danger : T.success,
                ),
              ),
            ),
        ],
      ),
      body: AppBackdrop(
        glowAt: const Alignment(0, -0.95),
        child: ResponsiveBody(maxWidth: 600, child: _buildPhase()),
      ),
    );
  }

  String _appBarTitle() {
    switch (_phase) {
      case 'results':
        return 'Round ${_currentRound.clamp(1, _totalRounds)} result';
      case 'game-over':
        return 'Final scores';
      default:
        return 'Round $_currentRound of $_totalRounds';
    }
  }

  Widget _buildPhase() {
    switch (_phase) {
      case 'word-reveal':
        return _buildWordReveal();
      case 'clue':
        return _buildCluePhase();
      case 'voting':
        return _buildVoting();
      case 'results':
        return _buildResults();
      case 'game-over':
        return _buildGameOver();
      default:
        return const Center(child: CircularProgressIndicator());
    }
  }

  // ---------------------------------------------------------------------------
  // Word reveal — the one card a player must keep private
  // ---------------------------------------------------------------------------

  Widget _buildWordReveal() {
    final imposter = _isImposter == true;
    final tone = imposter ? T.danger : T.success;
    return _scrollable(
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Eyebrow(
            imposter ? 'You are the impostor' : 'You are on the team',
            color: tone,
          ),
          const SizedBox(height: S.md),
          Text(
            imposter ? 'Blend in.\nEveryone else has a word.' : 'One of you is\nbluffing.',
            style: Type.display.copyWith(fontSize: 36),
          ),
          const SizedBox(height: S.xl),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: S.xl,
              vertical: S.xxl,
            ),
            decoration: BoxDecoration(
              color: T.surface,
              borderRadius: BorderRadius.circular(R.lg),
              border: Border.all(color: tone.withValues(alpha: 0.55), width: 1.5),
              boxShadow: Shadow.high,
            ),
            child: Column(
              children: [
                Eyebrow('Your secret word', color: T.muted),
                const SizedBox(height: S.lg),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _myWord ?? '???',
                    style: Type.roomCode.copyWith(
                      fontSize: 40,
                      letterSpacing: 1,
                      color: T.heading,
                    ),
                  ),
                ),
                const SizedBox(height: S.lg),
                Text(
                  imposter
                      ? 'You do not know it. Give a clue that fits in, not one that gives you away.'
                      : 'Give a one-word clue that proves you know it without saying it.',
                  textAlign: TextAlign.center,
                  style: Type.caption.copyWith(color: T.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: S.xl),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: S.md),
              Text('Waiting for the clue round…', style: Type.caption),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Clue round
  // ---------------------------------------------------------------------------

  Widget _buildCluePhase() {
    final sent = _players.where((p) => p['hasGivenClue'] == true).length;
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(S.xl, S.md, S.xl, S.xxl),
      children: [
        SurfaceCard(
          padding: const EdgeInsets.all(S.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTimerBar(),
              const SizedBox(height: S.md),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _clueController,
                      enabled: !_hasClued && !_sendingClue,
                      textInputAction: TextInputAction.send,
                      textCapitalization: TextCapitalization.none,
                      style: Type.body.copyWith(color: T.heading),
                      decoration: InputDecoration(
                        hintText: _hasClued
                            ? 'Clue sent — waiting for the rest'
                            : _sendingClue
                                ? 'Sending…'
                                : 'One word clue…',
                      ),
                      onSubmitted: (_) => _submitClue(),
                    ),
                  ),
                  const SizedBox(width: S.sm),
                  SizedBox(
                    height: 54,
                    width: 84,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(84, 54),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed:
                          _hasClued || _sendingClue ? null : _submitClue,
                      child: const Text('Send'),
                    ),
                  ),
                ],
              ),
              if (_clueError != null) ...[
                const SizedBox(height: S.md),
                InlineNote(_clueError!),
              ],
            ],
          ),
        ),
        const SizedBox(height: S.xl),
        Row(
          children: [
            const Eyebrow('Clues in', color: T.muted),
            const SizedBox(width: S.sm),
            Text('$sent/${_players.length}',
                style: Type.numeral.copyWith(color: T.muted)),
          ],
        ),
        const SizedBox(height: S.md),
        Wrap(
          spacing: S.sm,
          runSpacing: S.sm,
          children: _players.map((player) {
            final hasSent = player['hasGivenClue'] == true;
            final me = player['id'] == _socket.playerId;
            return Pill(
              me ? '${player['name']} (you)' : '${player['name']}',
              tone: hasSent ? T.success : T.muted,
            );
          }).toList(),
        ),
        const SizedBox(height: S.xl),
        const Eyebrow('Clue trail · everyone sees this', color: T.muted),
        const SizedBox(height: S.md),
        if (_clues.isEmpty)
          SurfaceCard(
            padding: const EdgeInsets.symmetric(
              horizontal: S.lg,
              vertical: S.xl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No clues yet', style: Type.title.copyWith(fontSize: 16)),
                const SizedBox(height: S.xs),
                Text(
                  'Read the room. Be the first to speak, or let someone else tip their hand.',
                  style: Type.caption,
                ),
              ],
            ),
          ),
        for (final clue in _clues) _ClueRow(clue: clue, myId: _socket.playerId),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Voting
  // ---------------------------------------------------------------------------

  Widget _buildVoting() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(S.xl, S.md, S.xl, S.xxl),
      children: [
        _buildTimerBar(),
        const SizedBox(height: S.xl),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: S.lg,
            vertical: S.lg,
          ),
          decoration: BoxDecoration(
            color: _hasVoted ? T.surface : T.dangerSoft,
            borderRadius: BorderRadius.circular(R.sm),
            border: Border.all(
              color: _hasVoted
                  ? T.line
                  : T.danger.withValues(alpha: 0.5),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Eyebrow(
                _hasVoted ? 'Vote locked in' : 'Cast your vote',
                color: _hasVoted ? T.success : T.danger,
              ),
              const SizedBox(height: S.xs),
              Text(
                _hasVoted
                    ? 'Waiting for the other players to vote.'
                    : 'Who was bluffing?',
                style: Type.headline.copyWith(fontSize: 22),
              ),
            ],
          ),
        ),
        const SizedBox(height: S.lg),
        for (final player in _players)
          _VoteRow(
            player: player,
            isMe: player['id'] == _socket.playerId,
            hasVoted: _hasVoted,
            onTap: () => _submitVote(player['id']),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Round result
  // ---------------------------------------------------------------------------

  Widget _buildResults() {
    final winner = _result?['winner'];
    final imposterName = _result?['imposterName'];
    final teamWon = winner == 'team';
    final tone = teamWon ? T.success : T.danger;
    return _scrollable(
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Eyebrow(teamWon ? 'The table found them' : 'They got away', color: tone),
          const SizedBox(height: S.md),
          Text(
            teamWon ? 'Team wins.' : 'Imposter wins.',
            style: Type.display.copyWith(color: tone),
          ),
          const SizedBox(height: S.xl),
          SurfaceCard(
            padding: const EdgeInsets.all(S.xl),
            child: Column(
              children: [
                Eyebrow('The imposter was', color: T.muted),
                const SizedBox(height: S.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    PlayerAvatar('${imposterName ?? '?'}', tone: T.danger),
                    const SizedBox(width: S.md),
                    Flexible(
                      child: Text(
                        '${imposterName ?? '???'}',
                        style: Type.headline.copyWith(fontSize: 23),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: S.xl),
                const Divider(),
                const SizedBox(height: S.lg),
                Row(
                  children: [
                    Expanded(
                      child: _WordColumn(
                        label: 'Team word',
                        word: '${_result?['teamWord'] ?? '???'}',
                        tone: T.success,
                      ),
                    ),
                    Container(width: 1, height: 44, color: T.line),
                    Expanded(
                      child: _WordColumn(
                        label: 'Imposter word',
                        word: '${_result?['imposterWord'] ?? '???'}',
                        tone: T.danger,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: S.xl),
          _buildRunningScores(),
          const SizedBox(height: S.lg),
          Text(
            'Next round starts on its own. Closing the screen returns you to the lobby.',
            textAlign: TextAlign.center,
            style: Type.caption,
          ),
          const SizedBox(height: S.lg),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.meeting_room_outlined, size: 20),
            label: const Text('Back to lobby'),
          ),
        ],
      ),
    );
  }

  Widget _buildRunningScores() {
    final scores = _result?['scores'] as List? ?? [];
    if (scores.isEmpty) return const SizedBox.shrink();
    return _ScoreTable(title: 'Scoreboard', scores: scores);
  }

  // ---------------------------------------------------------------------------
  // Game over
  // ---------------------------------------------------------------------------

  Widget _buildGameOver() {
    final scores = _gameOver?['scores'] as List? ?? [];
    return _scrollable(
      Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Eyebrow('Match complete'),
          const SizedBox(height: S.md),
          const Text('Final scores.', style: Type.display),
          const SizedBox(height: S.xl),
          _ScoreTable(title: 'Standings', scores: scores, highlightFirst: true),
          const SizedBox(height: S.xl),
          OutlinedButton.icon(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.meeting_room_outlined, size: 20),
            label: const Text('Back to lobby'),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Shared pieces
  // ---------------------------------------------------------------------------

  Widget _scrollable(Widget child) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(S.xl, S.xl, S.xl, S.xxl),
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTimerBar() {
    final remaining = (_timer / _timerMax).clamp(0.0, 1.0);
    final tone = remaining <= 0.2
        ? T.danger
        : remaining <= 0.5
            ? T.accent
            : T.success;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.timer_outlined, size: 18, color: tone),
            const SizedBox(width: S.sm),
            Text(
              '${_timer.toString().padLeft(2, '0')}s',
              style: Type.numeral.copyWith(color: T.heading),
            ),
            const Spacer(),
            Text(
              _phase == 'voting'
                  ? 'Final vote'
                  : 'Round $_currentRound/$_totalRounds',
              style: Type.caption,
            ),
          ],
        ),
        const SizedBox(height: S.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: remaining,
            minHeight: 6,
            backgroundColor: T.surfaceHigh,
            valueColor: AlwaysStoppedAnimation<Color>(tone),
            semanticsLabel: 'Time remaining',
            semanticsValue: '$_timer seconds',
          ),
        ),
      ],
    );
  }
}

class _ClueRow extends StatelessWidget {
  final Map clue;
  final String? myId;
  const _ClueRow({required this.clue, required this.myId});

  @override
  Widget build(BuildContext context) {
    final name = '${clue['playerName'] ?? 'Player'}';
    final isMe = clue['playerId'] == myId;
    return Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: SurfaceCard(
        padding: const EdgeInsets.all(S.md),
        color: isMe ? T.surfaceHigh : T.surface,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PlayerAvatar(name, size: 36),
            const SizedBox(width: S.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isMe ? '$name (you)' : name,
                    style: Type.caption.copyWith(
                      color: T.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${clue['clue'] ?? ''}',
                    style: Type.title.copyWith(fontSize: 17, color: T.accent),
                  ),
                ],
              ),
            ),
            if (clue['round'] != null)
              Text('R${clue['round']}', style: Type.caption),
          ],
        ),
      ),
    );
  }
}

class _VoteRow extends StatelessWidget {
  final Map player;
  final bool isMe;
  final bool hasVoted;
  final VoidCallback onTap;
  const _VoteRow({
    required this.player,
    required this.isMe,
    required this.hasVoted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final name = '${player['name'] ?? 'Player'}';
    final clues = player['clueCount'];
    return Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: Material(
        color: T.surface,
        borderRadius: BorderRadius.circular(R.sm),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: hasVoted ? null : onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(
              horizontal: S.md,
              vertical: S.md,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(R.sm),
              border: Border.all(color: T.line),
            ),
            child: Row(
              children: [
                PlayerAvatar(name,
                    tone: isMe ? T.accent : T.muted,
                    size: 38),
                const SizedBox(width: S.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isMe ? '$name (you)' : name,
                        style: Type.body.copyWith(
                          color: T.heading,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (clues != null)
                        Text('$clues clue${clues == 1 ? '' : 's'}',
                            style: Type.caption),
                    ],
                  ),
                ),
                Text(
                  hasVoted ? 'Vote sent' : 'Vote',
                  style: TextStyle(
                    color: hasVoted ? T.muted : T.accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: S.xs),
                Icon(
                  Icons.arrow_forward,
                  size: 18,
                  color: hasVoted ? T.muted : T.accent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WordColumn extends StatelessWidget {
  final String label;
  final String word;
  final Color tone;
  const _WordColumn({
    required this.label,
    required this.word,
    required this.tone,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label.toUpperCase(),
            style: Type.eyebrow.copyWith(color: T.muted, fontSize: 10)),
        const SizedBox(height: S.xs),
        Text(
          word,
          textAlign: TextAlign.center,
          style: Type.title.copyWith(fontSize: 19, color: tone),
        ),
      ],
    );
  }
}

class _ScoreTable extends StatelessWidget {
  final String title;
  final List scores;
  final bool highlightFirst;
  const _ScoreTable({
    required this.title,
    required this.scores,
    this.highlightFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(S.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow(title, color: T.muted),
          const SizedBox(height: S.md),
          if (scores.isEmpty)
            Text('No scores recorded yet.', style: Type.caption)
          else
            ...List.generate(scores.length, (index) {
              final p = scores[index];
              final isTop = highlightFirst && index == 0;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: S.sm),
                child: Row(
                  children: [
                    SizedBox(
                      width: 24,
                      child: Text(
                        '${index + 1}',
                        style: Type.numeral.copyWith(
                          color: isTop ? T.accent : T.muted,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        '${p['name'] ?? 'Player'}',
                        style: Type.body.copyWith(
                          color: isTop ? T.accent : T.text,
                          fontWeight:
                              isTop ? FontWeight.w700 : FontWeight.w500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text('${p['score'] ?? 0}',
                        style: Type.numeral.copyWith(
                          color: isTop ? T.accent : T.heading,
                        )),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
