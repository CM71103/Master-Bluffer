import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/socket_service.dart';
import '../services/firestore_service.dart';
import '../services/notification_service.dart';
import '../theme.dart';

class LobbyScreen extends StatefulWidget {
  const LobbyScreen({super.key});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> {
  final SocketService _socket = SocketService.instance;
  final TextEditingController _codeController = TextEditingController();

  String? _roomCode;
  List<dynamic> _players = [];
  bool _isHost = false;
  bool _joined = false;
  bool _connecting = false;
  String? _status;
  String? _error;
  Timer? _roomRequestTimer;
  int _rounds = 1;
  String _category = 'foods';
  static const _categories = <String, String>{
    'foods': 'Foods',
    'football': 'Football',
    'animals': 'Animals',
    'places': 'Places',
  };

  String get _playerName {
    final user = FirebaseAuth.instance.currentUser;
    if (user?.isAnonymous == true) return 'Guest';
    final n = user?.displayName;
    return (n != null && n.isNotEmpty ? n : (user?.email ?? 'Player')).toString();
  }

  @override
  void initState() {
    super.initState();
    _socket.connect();
    _setupListeners();
  }

  void _setupListeners() {
    _socket.onRoomCreated((data) {
      if (!mounted) return;
      _roomRequestTimer?.cancel();
      setState(() {
        _roomCode = data['code'] as String;
        _isHost = true;
        _joined = true;
        _players = (data['players'] as List).toList();
        _category = (data['category'] as String?) ?? 'foods';
        _error = null;
        _status = null;
        _connecting = false;
      });
      _socket.roomCode = _roomCode;
      _confirmRoom(isHost: true);
    });

    _socket.onRoomJoined((data) {
      if (!mounted) return;
      _roomRequestTimer?.cancel();
      setState(() {
        _roomCode = data['code'] as String;
        _isHost = data['hostId'] == _socket.playerId;
        _joined = true;
        _players = (data['players'] as List).toList();
        _category = (data['category'] as String?) ?? 'foods';
        _error = null;
        _status = null;
        _connecting = false;
      });
      _socket.roomCode = _roomCode;
      _confirmRoom(isHost: false);
    });

    _socket.onPlayersUpdated((data) {
      if (!mounted) return;
      setState(() => _players = data);
    });

    _socket.onHostChanged((data) {
      if (!mounted) return;
      setState(() => _isHost = data['hostId'] == _socket.playerId);
    });

    _socket.onCategoryUpdated((data) {
      if (!mounted) return;
      setState(() => _category = data['category'] as String);
    });

    _socket.onError((data) {
      if (!mounted) return;
      _roomRequestTimer?.cancel();
      setState(() {
        _connecting = false;
        _status = null;
        _error = (data['message'] as String?) ?? 'Something went wrong';
      });
    });

    // The server sends the role just before the phase change, so listen for it
    // here; SocketService remembers it for the game screen.
    _socket.onRoleAssigned((_) {});

    _socket.onPhaseChange((data) {
      if (!mounted) return;
      if (data['phase'] == 'word-reveal') {
        _socket.players = _players;
        NotificationService.instance
            .show('Game started!', 'Room $_roomCode - check your secret role.');
        Navigator.pushNamed(context, '/game').then((_) {
          // The game screen replaced our socket listeners; restore them.
          if (!mounted) return;
          _setupListeners();
          final latest = _socket.currentPlayers;
          if (latest != null) setState(() => _players = latest);
        });
      }
    });
  }

  /// Saves the room to Firebase and shows a device notification. The room code
  /// itself is already the biggest thing on screen, so this no longer covers
  /// the lobby with a dialog.
  Future<void> _confirmRoom({required bool isHost}) async {
    final code = _roomCode!;
    await FirestoreService.instance.saveRoom(
      code: code,
      playerName: _playerName,
      isHost: isHost,
    );
    NotificationService.instance.show(
      isHost ? 'Room created' : 'Room joined',
      'Room $code is ready. Share the code with your friends!',
    );
    if (!mounted) return;
    final saveError = FirestoreService.instance.lastRoomSaveError;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saveError == null
              ? (isHost ? 'Room $code is live — read it out.' : 'Joined room $code')
              : 'Room $code is live. Cloud history unavailable: $saveError',
        ),
      ),
    );
  }

  Future<void> _createRoom() async {
    if (!await _connectForRoom()) return;
    _beginRoomRequest('Setting the table…');
    _socket.createRoom(_playerName,
        uid: FirebaseAuth.instance.currentUser?.uid,
        rounds: _rounds,
        category: _category);
  }

  Future<void> _joinRoom() async {
    final code = _codeController.text.trim().toUpperCase();
    if (code.length != 6) {
      setState(() => _error = 'A room code is exactly 6 letters.');
      return;
    }
    if (!await _connectForRoom()) return;
    _beginRoomRequest('Joining room $code…');
    _socket.joinRoom(code, _playerName,
        uid: FirebaseAuth.instance.currentUser?.uid);
  }

  void _beginRoomRequest(String status) {
    setState(() {
      _status = status;
      _error = null;
    });
    _roomRequestTimer?.cancel();
    _roomRequestTimer = Timer(const Duration(seconds: 20), () {
      if (!mounted || !_connecting) return;
      setState(() {
        _connecting = false;
        _status = null;
        _error = 'The server did not confirm the room within 20 seconds. '
            'Please try again.';
      });
    });
  }

  Future<bool> _connectForRoom() async {
    if (_connecting) return false;
    setState(() {
      _connecting = true;
      _error = null;
      _status = 'Connecting…';
    });
    final connected = await _socket.waitForConnection();
    if (!mounted) return false;
    setState(() {
      _connecting = connected;
      if (!connected) _status = null;
      _error = connected
          ? null
          : 'Cannot reach the game server: ${_socket.lastConnectionError ?? 'connection timed out'}. Check your network and try again.';    });
    return connected;
  }

  void _toggleReady() {
    HapticFeedback.selectionClick();
    _socket.toggleReady();
  }

  void _startGame() => _socket.startGame();

  void _copyCode() {
    final code = _roomCode;
    if (code == null) return;
    HapticFeedback.selectionClick();
    Clipboard.setData(ClipboardData(text: code));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('Code $code copied')));
  }

  @override
  void dispose() {
    _roomRequestTimer?.cancel();
    // Leaving the lobby screen means leaving the room.
    if (_joined) {
      final code = _socket.roomCode;
      if (code != null) FirestoreService.instance.leaveRoom(code);
      _socket.leaveRoom();
    }
    _codeController.dispose();
    super.dispose();
  }

  bool get _iAmReady =>
      _players.any((p) => p['id'] == _socket.playerId && p['isReady'] == true);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: T.bg,
      appBar: AppBar(
        title: Text(_joined ? 'Your table' : 'Pick a table'),
        leading: _joined
            ? IconButton(
                tooltip: 'Leave room',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        actions: [
          if (_joined)
            Padding(
              padding: const EdgeInsets.only(right: S.sm),
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Leave'),
              ),
            ),
        ],
      ),
      body: AppBackdrop(
        glowAt: const Alignment(0, -1),
        child: ResponsiveBody(
          maxWidth: 520,
          child: _joined ? _buildRoom() : _buildEntry(),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Not in a room yet
  // ---------------------------------------------------------------------------

  Widget _buildEntry() {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(S.xl, S.lg, S.xl, S.xxl),
      children: [
        Eyebrow('Playing as $_playerName'),
        const SizedBox(height: S.md),
        const Text('Take a seat.', style: Type.display),
        const SizedBox(height: S.md),
        Text(
          'Join friends with their six-letter code, or start a new table and '
          'choose the words you play with.',
          style: Type.body.copyWith(color: T.muted),
        ),
        const SizedBox(height: S.xxl),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Join a room', color: T.muted),
              const SizedBox(height: S.md),
              TextField(
                controller: _codeController,
                textCapitalization: TextCapitalization.characters,
                maxLength: 6,
                textAlign: TextAlign.center,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
                ],
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 8,
                  color: T.heading,
                ),
                decoration: const InputDecoration(
                  hintText: 'ABC123',
                  counterText: '',
                  contentPadding: EdgeInsets.symmetric(vertical: S.lg),
                ),
                onSubmitted: (_) => _joinRoom(),
              ),
              const SizedBox(height: S.md),
              FilledButton(
                onPressed: _connecting ? null : _joinRoom,
                child: Text(_connecting ? 'Working…' : 'Join room'),
              ),
            ],
          ),
        ),
        const SizedBox(height: S.xxl),
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: S.md),
              child: Text('or host', style: Type.caption),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: S.xl),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('New room', color: T.muted),
              const SizedBox(height: S.md),
              Text('Word category', style: Type.caption),
              const SizedBox(height: S.sm),
              Wrap(
                spacing: S.sm,
                runSpacing: S.sm,
                children: _categories.entries.map((entry) {
                  final selected = entry.key == _category;
                  return ChoiceChip(
                    label: Text(entry.value),
                    selected: selected,
                    showCheckmark: false,
                    selectedColor: T.accent,
                    backgroundColor: T.surfaceHigh,
                    side: BorderSide(color: selected ? T.accent : T.line),
                    labelStyle: TextStyle(
                      color: selected ? T.onAccent : T.text,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    onSelected: _connecting
                        ? null
                        : (_) => setState(() => _category = entry.key),
                  );
                }).toList(),
              ),
              const SizedBox(height: S.xl),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Rounds', style: Type.caption),
                        const SizedBox(height: 2),
                        Text(
                          '$_rounds ${_rounds == 1 ? 'round' : 'rounds'}',
                          style: Type.body.copyWith(color: T.heading),
                        ),
                      ],
                    ),
                  ),
                  _Stepper(
                    onMinus: _rounds > 1
                        ? () => setState(() => _rounds -= 1)
                        : null,
                    onPlus: _rounds < 10
                        ? () => setState(() => _rounds += 1)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: S.xl),
              FilledButton.icon(
                onPressed: _connecting ? null : _createRoom,
                icon: const Icon(Icons.add, size: 20),
                label: const Text('Create a room'),
              ),
            ],
          ),
        ),
        if (_status != null || _error != null) ...[
          const SizedBox(height: S.lg),
          if (_error != null)
            InlineNote(_error!)
          else
            InlineNote(
              _status!,
              tone: T.accent,
              icon: Icons.hourglass_top,
            ),
        ],
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // In a room
  // ---------------------------------------------------------------------------

  Widget _buildRoom() {
    final readyCount = _players.where((p) => p['isReady'] == true).length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(S.xl, S.sm, S.xl, S.xl),
            children: [
              // The one focal point of this screen.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: S.lg,
                  vertical: S.xl,
                ),
                decoration: BoxDecoration(
                  color: T.surface,
                  borderRadius: BorderRadius.circular(R.lg),
                  border: Border.all(color: T.accent.withValues(alpha: 0.45)),
                  boxShadow: Shadow.high,
                ),
                child: Column(
                  children: [
                    const Eyebrow('Room code · read it out'),
                    const SizedBox(height: S.md),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(_roomCode ?? '', style: Type.roomCode),
                    ),
                    const SizedBox(height: S.md),
                    TextButton.icon(
                      onPressed: _copyCode,
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: const Text('Copy code'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: S.xl),
              Row(
                children: [
                  const Eyebrow('Words', color: T.muted),
                  const SizedBox(width: S.md),
                  if (!_isHost) Pill(_categories[_category] ?? _category),
                ],
              ),
              if (_isHost) ...[
                const SizedBox(height: S.sm),
                Wrap(
                  spacing: S.sm,
                  runSpacing: S.sm,
                  children: _categories.entries.map((entry) {
                    final selected = entry.key == _category;
                    return ChoiceChip(
                      label: Text(entry.value),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: T.accent,
                      backgroundColor: T.surfaceHigh,
                      side: BorderSide(color: selected ? T.accent : T.line),
                      labelStyle: TextStyle(
                        color: selected ? T.onAccent : T.text,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      onSelected: (_) => _socket.setCategory(entry.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: S.xs),
                Text('Choose before starting', style: Type.caption),
              ],
              const SizedBox(height: S.xl),
              Row(
                children: [
                  const Eyebrow('Players', color: T.muted),
                  const SizedBox(width: S.sm),
                  Text('${_players.length}/10',
                      style: Type.numeral.copyWith(color: T.muted)),
                  const Spacer(),
                  if (_players.isNotEmpty)
                    Text('$readyCount ready', style: Type.caption),
                ],
              ),
              const SizedBox(height: S.md),
              for (var i = 0; i < _players.length; i++)
                _PlayerRow(
                  player: _players[i],
                  isMe: _players[i]['id'] == _socket.playerId,
                  isHostPlayer: _players[i]['id'] == _roomHostId,
                ),
              if (_players.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: S.xl),
                  child: Text(
                    'Waiting for the room to fill. Share the code above.',
                    style: Type.caption,
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: S.lg),
                InlineNote(_error!),
              ],
            ],
          ),
        ),
        _RoomActions(
          isHost: _isHost,
          isReady: _iAmReady,
          canStart: _players.length >= 2,
          playerCount: _players.length,
          onToggleReady: _toggleReady,
          onStart: _startGame,
        ),
      ],
    );
  }

  /// The host is whoever created the room; the server reports it through
  /// player records only, so fall back to the first player.
  String? get _roomHostId {
    for (final p in _players) {
      if (p['isHost'] == true) return p['id'] as String?;
    }
    return null;
  }
}

class _PlayerRow extends StatelessWidget {
  final Map player;
  final bool isMe;
  final bool isHostPlayer;
  const _PlayerRow({
    required this.player,
    required this.isMe,
    required this.isHostPlayer,
  });

  @override
  Widget build(BuildContext context) {
    final ready = player['isReady'] == true;
    final name = (player['name'] ?? 'Player').toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: S.sm),
      child: SurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: S.md, vertical: S.md),
        color: isMe ? T.surfaceHigh : T.surface,
        borderColor: isMe ? T.accent.withValues(alpha: 0.35) : T.line,
        child: Row(
          children: [
            PlayerAvatar(name, tone: ready ? T.success : T.muted),
            const SizedBox(width: S.md),
            Expanded(
              child: Text(
                isMe ? '$name (you)' : name,
                style: Type.body.copyWith(
                  color: T.heading,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isHostPlayer) ...[
              const Pill('Host', tone: T.accent),
              const SizedBox(width: S.sm),
            ],
            Pill(ready ? 'Ready' : 'Waiting',
                tone: ready ? T.success : T.muted),
          ],
        ),
      ),
    );
  }
}

class _RoomActions extends StatelessWidget {
  final bool isHost;
  final bool isReady;
  final bool canStart;
  final int playerCount;
  final VoidCallback onToggleReady;
  final VoidCallback onStart;

  const _RoomActions({
    required this.isHost,
    required this.isReady,
    required this.canStart,
    required this.playerCount,
    required this.onToggleReady,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        S.xl,
        S.lg,
        S.xl,
        S.lg + MediaQuery.of(context).padding.bottom,
      ),
      decoration: const BoxDecoration(
        color: T.bg,
        border: Border(top: BorderSide(color: T.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
            onPressed: onToggleReady,
            icon: Icon(
              isReady ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 20,
              color: isReady ? T.success : T.text,
            ),
            label: Text(isReady ? "You're ready" : "I'm ready"),
          ),
          const SizedBox(height: S.md),
          if (isHost)
            FilledButton.icon(
              onPressed: canStart ? onStart : null,
              icon: const Icon(Icons.play_arrow_rounded, size: 22),
              label: Text(
                canStart ? 'Start the round' : 'Need $playerCount more player',
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: S.sm),
                Text('Waiting for the host to start', style: Type.caption),
              ],
            ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  const _Stepper({this.onMinus, this.onPlus});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StepButton(icon: Icons.remove, onPressed: onMinus),
        const SizedBox(width: S.sm),
        _StepButton(icon: Icons.add, onPressed: onPlus),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  const _StepButton({required this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(44, 44),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(R.sm),
          ),
        ),
        child: Icon(icon, size: 20),
      ),
    );
  }
}
