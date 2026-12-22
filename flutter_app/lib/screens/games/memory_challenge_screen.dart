import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../state/couple_controller.dart';

/// Card-matching game. Scores are saved to the couple so partners can compete
/// for the best score (each plays on their own phone, any time).
class MemoryChallengeScreen extends StatefulWidget {
  const MemoryChallengeScreen({super.key});
  @override
  State<MemoryChallengeScreen> createState() => _MemoryChallengeScreenState();
}

class _MemoryChallengeScreenState extends State<MemoryChallengeScreen> {
  static const _symbols = ['💖', '🌹', '💍', '🎁', '🌙', '☀️', '🎶', '🍷'];
  late List<int> _cards;
  late List<bool> _up;
  late List<bool> _matched;
  int? _first;
  bool _lock = false;
  int _moves = 0;
  int _seconds = 0;
  Timer? _timer;
  bool _won = false;
  int? _bestMine;
  int? _bestPartner;
  String? _partnerName;

  @override
  void initState() {
    super.initState();
    _newGame();
    _loadBest();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _newGame() {
    _timer?.cancel();
    _timer = null;
    final deck = [for (var i = 0; i < _symbols.length; i++) ...[i, i]]..shuffle();
    setState(() {
      _cards = deck;
      _up = List.filled(deck.length, false);
      _matched = List.filled(deck.length, false);
      _first = null;
      _lock = false;
      _moves = 0;
      _seconds = 0;
      _won = false;
    });
  }

  Future<void> _loadBest() async {
    try {
      final api = context.read<Api>();
      final list = await api.fetchSessions(type: 'memory_challenge', limit: 60);
      int? mine;
      int? theirs;
      for (final s in list) {
        final score = (s.meta['score'] as num?)?.toInt();
        if (score == null) continue;
        if (s.createdBy == api.uid) {
          if (mine == null || score > mine) mine = score;
        } else {
          if (theirs == null || score > theirs) theirs = score;
        }
      }
      if (!mounted) return;
      setState(() {
        _bestMine = mine;
        _bestPartner = theirs;
        _partnerName = context.read<CoupleController>().partner?.profile.displayName;
      });
    } catch (_) {}
  }

  void _tap(int i) {
    if (_lock || _up[i] || _matched[i] || _won) return;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
    setState(() => _up[i] = true);
    if (_first == null) {
      _first = i;
      return;
    }
    final a = _first!;
    _first = null;
    setState(() => _moves++);
    if (_cards[a] == _cards[i]) {
      setState(() {
        _matched[a] = true;
        _matched[i] = true;
      });
      if (_matched.every((m) => m)) _finish();
    } else {
      _lock = true;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        setState(() {
          _up[a] = false;
          _up[i] = false;
          _lock = false;
        });
      });
    }
  }

  int get _score => (1000 - _moves * 20 - _seconds * 3).clamp(50, 1000);

  Future<void> _finish() async {
    _timer?.cancel();
    setState(() => _won = true);
    final score = _score;
    final couple = context.read<CoupleController>();
    if (couple.coupleId != null) {
      try {
        await context.read<Api>().createSession(couple.coupleId!, 'memory_challenge', const [],
            status: 'finished', meta: {'moves': _moves, 'seconds': _seconds, 'score': score});
        await _loadBest();
      } catch (_) {}
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(ctx.t('you_won')),
        content: Text(ctx.t('mc_result', {'moves': '$_moves', 'seconds': '$_seconds', 'score': '$score'})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.t('close'))),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _newGame();
            },
            child: Text(ctx.t('play_again')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.t('game_memory_challenge')), actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _newGame)]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            Row(children: [
              Expanded(child: _Stat(icon: Icons.touch_app, label: context.t('moves'), value: '$_moves')),
              const SizedBox(width: 10),
              Expanded(child: _Stat(icon: Icons.timer, label: context.t('time'), value: '${_seconds}s')),
              const SizedBox(width: 10),
              Expanded(child: _Stat(icon: Icons.star, label: context.t('best'), value: _bestMine == null ? '-' : '$_bestMine')),
            ]),
            if (_partnerName != null && _bestPartner != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(context.t('partner_best', {'name': _partnerName!, 'n': '$_bestPartner'}), style: TextStyle(fontSize: 12.5, color: cs.onSurface.fade(0.7))),
              ),
            const SizedBox(height: 16),
            Expanded(
              child: GridView.builder(
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 4, mainAxisSpacing: 10, crossAxisSpacing: 10),
                itemCount: _cards.length,
                itemBuilder: (_, i) {
                  final show = _up[i] || _matched[i];
                  return GestureDetector(
                    onTap: () => _tap(i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      decoration: BoxDecoration(
                        gradient: show ? null : AppColors.hero,
                        color: show ? (_matched[i] ? AppColors.teal.fade(0.18) : cs.surface) : null,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _matched[i] ? AppColors.teal : cs.onSurface.fade(0.1), width: _matched[i] ? 2 : 1),
                      ),
                      alignment: Alignment.center,
                      child: show ? Text(_symbols[_cards[i]], style: const TextStyle(fontSize: 32)) : Icon(Icons.favorite, color: Colors.white.fade(0.6)),
                    ),
                  );
                },
              ),
            ),
            Text(context.t('mc_hint'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurface.fade(0.7))),
          ]),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String label, value;
  const _Stat({required this.icon, required this.label, required this.value});
  @override
  Widget build(BuildContext context) => AppCard(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [Icon(icon, size: 18), Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)), Text(label, style: const TextStyle(fontSize: 11))]),
      );
}
