import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:math';

// ==========================================
// 1. DATA MODELS & CONSTANTS
// ==========================================

enum PlayerType { green, red, blue, yellow }

enum TokenState { home, path, won }

class Token {
  final int id;
  final PlayerType type;
  TokenState state;
  int position; // 0-51 (Path), 52-57 (Home Stretch)

  Token(this.id, this.type, {this.state = TokenState.home, this.position = 0});
}

class AppColors {
  static const Color green = Color(0xFF4CAF50);
  static const Color red = Color(0xFFFF5252);
  static const Color blue = Color(0xFF2196F3);
  static const Color yellow = Color(0xFFFFC107);
}

// ==========================================
// 2. COORDINATE MAPPING SYSTEM
// ==========================================
class BoardMap {
  static final List<List<int>> _path = [
    // Green Start Path (0-12)
    [6, 1],
    [6, 2],
    [6, 3],
    [6, 4],
    [6, 5],
    [5, 6],
    [4, 6],
    [3, 6],
    [2, 6],
    [1, 6],
    [0, 6],
    [0, 7],
    [0, 8],
    // Red Start Path (13-25)
    [1, 8],
    [2, 8],
    [3, 8],
    [4, 8],
    [5, 8],
    [6, 9],
    [6, 10],
    [6, 11],
    [6, 12],
    [6, 13],
    [6, 14],
    [7, 14],
    [8, 14],
    // Blue Start Path (26-38)
    [8, 13],
    [8, 12],
    [8, 11],
    [8, 10],
    [8, 9],
    [9, 8],
    [10, 8],
    [11, 8],
    [12, 8],
    [13, 8],
    [14, 8],
    [14, 7],
    [14, 6],
    // Yellow Start Path (39-51)
    [13, 6],
    [12, 6],
    [11, 6],
    [10, 6],
    [9, 6],
    [8, 5],
    [8, 4],
    [8, 3],
    [8, 2],
    [8, 1],
    [8, 0],
    [7, 0],
    [6, 0],
  ];

  static const Map<PlayerType, List<List<int>>> _homePaths = {
    PlayerType.green: [
      [7, 1],
      [7, 2],
      [7, 3],
      [7, 4],
      [7, 5],
      [7, 6],
    ],
    PlayerType.red: [
      [1, 7],
      [2, 7],
      [3, 7],
      [4, 7],
      [5, 7],
      [6, 7],
    ],
    PlayerType.blue: [
      [7, 13],
      [7, 12],
      [7, 11],
      [7, 10],
      [7, 9],
      [7, 8],
    ],
    PlayerType.yellow: [
      [13, 7],
      [12, 7],
      [11, 7],
      [10, 7],
      [9, 7],
      [8, 7],
    ],
  };

  static List<int> getCoordinates(PlayerType player, int stepIndex) {
    if (stepIndex > 50) {
      int homeIndex = stepIndex - 51;
      if (homeIndex < 6) return _homePaths[player]![homeIndex];
      return [7, 7]; // Center box (Win)
    }

    int offset = 0;
    switch (player) {
      case PlayerType.green:
        offset = 0;
        break;
      case PlayerType.red:
        offset = 13;
        break;
      case PlayerType.blue:
        offset = 26;
        break;
      case PlayerType.yellow:
        offset = 39;
        break;
    }

    int globalIndex = (stepIndex + offset) % 52;
    return _path[globalIndex];
  }
}

// ==========================================
// 3. GAME ENGINE (PROVIDER)
// ==========================================

class LudoProvider extends ChangeNotifier {
  int _diceValue = 0;
  bool _isRolling = false;

  // Game Configuration
  List<PlayerType> _activePlayers = [];
  int _currentPlayerIndex = 0;

  // Rule Logic
  int _consecutiveSixes = 0;

  List<Token> tokens = [];
  final List<int> _movableTokenIds = [];

  // Getters
  int get diceValue => _diceValue;
  bool get isRolling => _isRolling;
  PlayerType get currentTurn => _activePlayers.isNotEmpty
      ? _activePlayers[_currentPlayerIndex]
      : PlayerType.green;
  List<int> get movableTokenIds => _movableTokenIds;

  // ----------------------------------
  // SETUP
  // ----------------------------------
  void startGame(int playerCount) {
    _activePlayers.clear();

    // Standard Ludo Color setups
    if (playerCount == 2) {
      _activePlayers = [PlayerType.green, PlayerType.blue]; // Opposite corners
    } else if (playerCount == 3) {
      _activePlayers = [PlayerType.green, PlayerType.red, PlayerType.blue];
    } else {
      _activePlayers = [
        PlayerType.green,
        PlayerType.red,
        PlayerType.blue,
        PlayerType.yellow,
      ];
    }

    _currentPlayerIndex = 0;
    _diceValue = 0;
    _consecutiveSixes = 0;
    _initTokens();
    notifyListeners();
  }

  void _initTokens() {
    tokens = [];
    // Only generate tokens for active players
    for (var p in _activePlayers) {
      for (int i = 0; i < 4; i++) {
        tokens.add(Token(p.index * 4 + i, p));
      }
    }
  }

  // ----------------------------------
  // GAMEPLAY LOGIC
  // ----------------------------------

  Future<void> rollDice() async {
    if (_isRolling || _diceValue != 0) return;

    _isRolling = true;
    notifyListeners();

    // Animation
    for (int i = 0; i < 8; i++) {
      await Future.delayed(const Duration(milliseconds: 60));
      _diceValue = Random().nextInt(6) + 1;
      notifyListeners();
    }

    _isRolling = false;

    // --- RULE: CONSECUTIVE SIXES ---
    if (_diceValue == 6) {
      _consecutiveSixes++;
      if (_consecutiveSixes == 3) {
        // Penalty: Turn forfeited immediately
        await Future.delayed(const Duration(seconds: 1));
        _diceValue = 0;
        _consecutiveSixes = 0;
        _nextTurn();
        return;
      }
    } else {
      _consecutiveSixes = 0;
    }

    _calculateValidMoves();

    // Auto-skip if no moves
    if (_movableTokenIds.isEmpty) {
      await Future.delayed(const Duration(milliseconds: 500));
      // Even if it was a 6, if you can't move, you pass (unless we want to allow reroll on 6 without moving? Standard rule is pass).
      // Standard rule: If you roll 6 but have no valid move (locked), you pass?
      // Actually usually you need a 6 to open. If you have no open tokens and roll 3, you pass.
      // If you roll 6 and have no tokens, you can open.
      // So movableIds shouldn't be empty on 6 unless all tokens are Won.

      _nextTurn();
    }
    notifyListeners();
  }

  void _calculateValidMoves() {
    _movableTokenIds.clear();
    List<Token> myTokens = tokens.where((t) => t.type == currentTurn).toList();

    for (var t in myTokens) {
      if (t.state == TokenState.home) {
        if (_diceValue == 6) _movableTokenIds.add(t.id);
      } else if (t.state == TokenState.path) {
        // Check if move exceeds home run length (56)
        if (t.position + _diceValue <= 56) _movableTokenIds.add(t.id);
      }
    }
  }

  Future<void> moveToken(int tokenId) async {
    if (!_movableTokenIds.contains(tokenId)) return;

    Token t = tokens.firstWhere((t) => t.id == tokenId);

    // Logic: Move
    if (t.state == TokenState.home) {
      t.state = TokenState.path;
      t.position = 0;
    } else {
      t.position += _diceValue;
    }

    // Logic: Collision
    _checkCollision(t);

    // Logic: Win
    if (t.position == 56) {
      t.state = TokenState.won;
    }

    // Cleanup for next phase
    bool rolledSix = (_diceValue == 6);
    _diceValue = 0;
    _movableTokenIds.clear();
    notifyListeners();

    // Logic: Turn Switching
    if (rolledSix) {
      // Don't switch turn, allow roll again (unless it was the 3rd six, handled in rollDice)
    } else {
      await Future.delayed(const Duration(milliseconds: 200));
      _nextTurn();
    }
  }

  void _checkCollision(Token mover) {
    if (mover.position > 50) return; // Safe in home stretch

    // Safe spots logic (Optional: add safe spot check here if desired)
    // Standard safe spots: 0, 8, 13, 21... (relative to board).
    // For simplicity, we stick to standard kill logic.

    var moverCoord = BoardMap.getCoordinates(mover.type, mover.position);

    for (var t in tokens) {
      if (t.id == mover.id) continue;
      if (t.type == mover.type) continue;
      if (t.state != TokenState.path) continue;

      var targetCoord = BoardMap.getCoordinates(t.type, t.position);
      if (moverCoord[0] == targetCoord[0] && moverCoord[1] == targetCoord[1]) {
        // KILL!
        t.state = TokenState.home;
        t.position = 0;
      }
    }
  }

  void _nextTurn() {
    _consecutiveSixes = 0; // Reset counter for next player
    _currentPlayerIndex = (_currentPlayerIndex + 1) % _activePlayers.length;
    _diceValue = 0;
    notifyListeners();
  }
}

// ==========================================
// 4. MAIN & NAVIGATION
// ==========================================

void main() {
  runApp(
    MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => LudoProvider())],
      child: const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SetupScreen(),
      ),
    ),
  );
}

// ==========================================
// 5. SETUP SCREEN (New)
// ==========================================

class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.casino, size: 80, color: Color(0xFF6C63FF)),
            const SizedBox(height: 20),
            const Text(
              "LUDO MASTER",
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 50),
            const Text(
              "Select Players",
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
            const SizedBox(height: 20),

            _playerButton(context, 2, "2 Players"),
            _playerButton(context, 3, "3 Players"),
            _playerButton(context, 4, "4 Players"),
          ],
        ),
      ),
    );
  }

  Widget _playerButton(BuildContext context, int count, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF6C63FF),
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 50, vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        onPressed: () {
          Provider.of<LudoProvider>(context, listen: false).startGame(count);
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const LudoScreen()),
          );
        },
        child: Text(label, style: const TextStyle(fontSize: 18)),
      ),
    );
  }
}

// ==========================================
// 6. GAME SCREEN
// ==========================================

class LudoScreen extends StatelessWidget {
  const LudoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF0F2F5),
      body: SafeArea(
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios),
                    onPressed: () {
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (_) => const SetupScreen()),
                      );
                    },
                  ),
                  const Text(
                    "Ludo Game",
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),

            // THE BOARD
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    margin: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(5),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.2),
                          blurRadius: 10,
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [const BoardLayout(), const TokenLayer()],
                    ),
                  ),
                ),
              ),
            ),

            // CONTROLS
            const GameControls(),
          ],
        ),
      ),
    );
  }
}

// ==========================================
// 7. BOARD WIDGETS (Same as before)
// ==========================================

class BoardLayout extends StatelessWidget {
  const BoardLayout({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Row
        Expanded(
          flex: 6,
          child: Row(
            children: [
              _buildBase(AppColors.green),
              Expanded(
                flex: 3,
                child: _buildVerticalPath(AppColors.red, true),
              ), // Top Path
              _buildBase(AppColors.red),
            ],
          ),
        ),
        // Middle Row
        Expanded(
          flex: 3,
          child: Row(
            children: [
              Expanded(
                flex: 6,
                child: _buildHorizontalPath(AppColors.green, true),
              ),
              const Expanded(flex: 3, child: CenterBox()),
              Expanded(
                flex: 6,
                child: _buildHorizontalPath(AppColors.blue, false),
              ),
            ],
          ),
        ),
        // Bottom Row
        Expanded(
          flex: 6,
          child: Row(
            children: [
              _buildBase(AppColors.yellow),
              Expanded(
                flex: 3,
                child: _buildVerticalPath(AppColors.yellow, false),
              ), // Bottom Path
              _buildBase(AppColors.blue),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBase(Color color) {
    return Expanded(
      flex: 6,
      child: Container(
        margin: const EdgeInsets.all(0.5),
        color: color,
        child: Padding(
          padding: const EdgeInsets.all(15.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVerticalPath(Color color, bool isTop) {
    return Column(
      children: List.generate(6, (i) {
        return Expanded(
          child: Row(
            children: List.generate(3, (j) {
              Color cellColor = Colors.white;
              if (j == 1) cellColor = color.withOpacity(0.2);
              if (j == 1 && (isTop ? i > 0 : i < 5)) cellColor = color;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.all(0.5),
                  color: cellColor,
                  child:
                      (isTop && i == 2 && j == 0) ||
                          (!isTop && i == 3 && j == 2)
                      ? const Icon(Icons.star, size: 12, color: Colors.black26)
                      : null,
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  Widget _buildHorizontalPath(Color color, bool isLeft) {
    return Column(
      children: List.generate(3, (i) {
        return Expanded(
          child: Row(
            children: List.generate(6, (j) {
              Color cellColor = Colors.white;
              if (i == 1) cellColor = color.withOpacity(0.2);
              if (i == 1 && (isLeft ? j > 0 : j < 5)) cellColor = color;
              return Expanded(
                child: Container(
                  margin: const EdgeInsets.all(0.5),
                  color: cellColor,
                  child: (isLeft && i == 2 && j == 1)
                      ? const Icon(Icons.star, size: 12, color: Colors.black26)
                      : null,
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}

class CenterBox extends StatelessWidget {
  const CenterBox({super.key});
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: SweepGradient(
          colors: [
            AppColors.green,
            AppColors.red,
            AppColors.blue,
            AppColors.yellow,
            AppColors.green,
          ],
        ),
      ),
      child: const Center(child: Icon(Icons.emoji_events, color: Colors.white)),
    );
  }
}

// ==========================================
// 8. TOKEN LAYER & CONTROLS
// ==========================================

class TokenLayer extends StatelessWidget {
  const TokenLayer({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LudoProvider>(
      builder: (context, game, child) {
        return LayoutBuilder(
          builder: (context, constraints) {
            final cellSize = constraints.maxWidth / 15;

            return Stack(
              children: game.tokens.map((token) {
                double top = 0;
                double left = 0;

                if (token.state == TokenState.home) {
                  if (token.type == PlayerType.green) {
                    top = 2;
                    left = 2;
                  }
                  if (token.type == PlayerType.red) {
                    top = 2;
                    left = 11;
                  }
                  if (token.type == PlayerType.yellow) {
                    top = 11;
                    left = 2;
                  }
                  if (token.type == PlayerType.blue) {
                    top = 11;
                    left = 11;
                  }

                  int offsetIdx = token.id % 4;
                  top += (offsetIdx < 2 ? 0 : 1.5);
                  left += (offsetIdx % 2 == 0 ? 0 : 1.5);
                } else if (token.state == TokenState.path) {
                  var coord = BoardMap.getCoordinates(
                    token.type,
                    token.position,
                  );
                  top = coord[0].toDouble();
                  left = coord[1].toDouble();
                } else {
                  top = 7;
                  left = 7;
                }

                bool isMovable = game.movableTokenIds.contains(token.id);

                return AnimatedPositioned(
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                  top: top * cellSize + (cellSize * 0.1),
                  left: left * cellSize + (cellSize * 0.1),
                  width: cellSize * 0.8,
                  height: cellSize * 0.8,
                  child: GestureDetector(
                    onTap: () => game.moveToken(token.id),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _getPlayerColor(token.type),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: isMovable
                            ? [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.5),
                                  blurRadius: 8,
                                  spreadRadius: 2,
                                ),
                              ]
                            : [],
                      ),
                      child: isMovable
                          ? const Center(
                              child: Icon(
                                Icons.arrow_upward,
                                size: 12,
                                color: Colors.white,
                              ),
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            );
          },
        );
      },
    );
  }

  Color _getPlayerColor(PlayerType t) {
    switch (t) {
      case PlayerType.green:
        return AppColors.green;
      case PlayerType.red:
        return AppColors.red;
      case PlayerType.blue:
        return AppColors.blue;
      case PlayerType.yellow:
        return AppColors.yellow;
    }
  }
}

class GameControls extends StatelessWidget {
  const GameControls({super.key});

  @override
  Widget build(BuildContext context) {
    final game = context.watch<LudoProvider>();

    Color turnColor = _getPlayerColor(game.currentTurn);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 15,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                "TURN",
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
              Text(
                game.currentTurn.name.toUpperCase(),
                style: TextStyle(
                  color: turnColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                ),
              ),
            ],
          ),

          InkWell(
            onTap: game.rollDice,
            child: Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: game.isRolling ? Colors.grey[200] : turnColor,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: turnColor.withOpacity(0.4),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Center(
                child: game.isRolling
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        "${game.diceValue == 0 ? '?' : game.diceValue}",
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 30,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getPlayerColor(PlayerType t) {
    switch (t) {
      case PlayerType.green:
        return AppColors.green;
      case PlayerType.red:
        return AppColors.red;
      case PlayerType.blue:
        return AppColors.blue;
      case PlayerType.yellow:
        return AppColors.yellow;
    }
  }
}
