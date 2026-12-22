import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../core/utils.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../state/content_controller.dart';
import '../../state/couple_controller.dart';
import 'games_hub_screen.dart';

/// Real-time two-phone game. All rounds live in `game_sessions`, answers in
/// `game_answers`. The database hides a partner's answer until you have
/// answered the same round (see RLS), so nobody can peek.
class PartnerGameScreen extends StatefulWidget {
  final String sessionId;
  const PartnerGameScreen({super.key, required this.sessionId});
  @override
  State<PartnerGameScreen> createState() => _PartnerGameScreenState();
}

class _PartnerGameScreenState extends State<PartnerGameScreen> {
  late final Api api = context.read<Api>();
  GameSession? session;
  List<GameAnswer> answers = [];
  Object? error;
  bool loading = true;
  bool busy = false;
  StreamSubscription<GameSession?>? _sSub;
  StreamSubscription<List<GameAnswer>>? _aSub;

  // Per-round local input state.
  int _inputRound = -1;
  final Map<int, TextEditingController> _ctrls = {};
  TextEditingController _ctrl(int r) => _ctrls.putIfAbsent(r, () => TextEditingController());
  int? _selfPick;
  int? _guessPick;

  String get me => api.uid ?? '';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      session = await api.fetchSession(widget.sessionId);
      await _reloadAnswers();
      _sSub = api.watchSession(widget.sessionId).listen((s) {
        if (s != null && mounted) setState(() => session = s);
      }, onError: (_) {});
      _aSub = api.watchAnswers(widget.sessionId).listen((_) => _reloadAnswers(), onError: (_) {});
      error = null;
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _reloadAnswers() async {
    try {
      final a = await api.fetchAnswers(widget.sessionId);
      if (mounted) setState(() => answers = a);
    } catch (_) {}
  }

  @override
  void dispose() {
    _sSub?.cancel();
    _aSub?.cancel();
    for (final c in _ctrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  GameAnswer? _a(int r, String? user, String kind) {
    for (final a in answers) {
      if (a.round == r && a.userId == user && a.kind == kind) return a;
    }
    return null;
  }

  Future<void> _submit(int round, Map<String, String> values) async {
    setState(() => busy = true);
    try {
      await api.submitAnswers(widget.sessionId, round, values);
      await _reloadAnswers();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _next(int round) async {
    final s = session!;
    setState(() => busy = true);
    try {
      await api.advanceRound(s.id, round, last: round >= s.rounds.length - 1);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _resetInputs(int round) {
    if (_inputRound == round) return;
    _inputRound = round;
    _selfPick = null;
    _guessPick = null;
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return Scaffold(appBar: AppBar(), body: const LoadingView());
    if (error != null || session == null) {
      return Scaffold(appBar: AppBar(), body: ErrorView(error: error ?? StateError('x'), onRetry: () { setState(() { loading = true; }); _init(); }));
    }
    final s = session!;
    final couple = context.watch<CoupleController>();
    final content = context.watch<ContentController>();
    final partner = couple.partner;
    final partnerName = partner?.profile.displayName ?? context.t('partner');
    final total = s.rounds.length;
    final finished = s.finished || s.currentRound >= total;
    final round = finished ? total - 1 : s.currentRound;
    if (!finished) _resetInputs(round);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('game_${s.gameType}')),
        actions: [
          if (!s.finished)
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'end') {
                  final ok = await confirm(context, title: context.t('end_game'), message: context.t('end_game_msg'), danger: true);
                  if (ok) {
                    await api.abandonSession(s.id);
                    if (mounted) Navigator.pop(context);
                  }
                }
              },
              itemBuilder: (_) => [PopupMenuItem(value: 'end', child: Text(context.t('end_game')))],
            ),
        ],
      ),
      body: SafeArea(
        child: finished
            ? _Summary(session: s, answers: answers, me: me, partnerId: partner?.profile.id, partnerName: partnerName, content: content)
            : Column(children: [
                LinearProgressIndicator(value: (round + 1) / total, minHeight: 4),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Row(children: [
                    Text(context.t('round_of', {'n': '${round + 1}', 'total': '$total'}), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Pill(partnerName, icon: Icons.person),
                  ]),
                ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 350),
                    child: SingleChildScrollView(
                      key: ValueKey('round-$round'),
                      padding: const EdgeInsets.all(20),
                      child: _roundBody(context, s, round, content, partner?.profile.id, partnerName),
                    ),
                  ),
                ),
              ]),
      ),
    );
  }

  // ---------------------------------------------------------------- rounds
  Widget _roundBody(BuildContext context, GameSession s, int r, ContentController content, String? pid, String pName) {
    final lang = context.lang;
    final ids = s.rounds[r];
    final item = content.gameById[ids.first];
    if (item == null) {
      return Column(children: [Text(context.t('content_missing')), const SizedBox(height: 12), PrimaryButton(label: context.t('next'), onPressed: () => _next(r))]);
    }
    switch (s.gameType) {
      case 'would_you_rather':
        return _wyr(context, s, r, item, pid, pName, lang);
      case 'romantic_questions':
        return _romantic(context, r, item, pid, pName, lang);
      case 'who_knows':
        return _whoKnows(context, r, item, pid, pName, lang);
      case 'guess_my_answer':
        return _guess(context, s, r, item, pid, pName, lang);
      case 'truth_or_dare':
        return _truthDare(context, s, r, content, pid, pName, lang);
    }
    return const SizedBox();
  }

  Widget _prompt(BuildContext context, String text, {Color color = AppColors.wine}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(color: color.fade(0.12), borderRadius: BorderRadius.circular(24), border: Border.all(color: color.fade(0.3))),
        child: Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _waiting(BuildContext context, String name) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          const SizedBox(height: 40, width: 40, child: CircularProgressIndicator(strokeWidth: 3)),
          const SizedBox(height: 14),
          Text(context.t('waiting_for', {'name': name}), textAlign: TextAlign.center),
        ]),
      );

  Widget _nextButton(BuildContext context, int r, GameSession s) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: PrimaryButton(
          label: r >= s.rounds.length - 1 ? context.t('see_results') : context.t('next_round'),
          loading: busy,
          onPressed: () => _next(r),
          icon: Icons.arrow_forward,
        ),
      );

  String _opt(GameItem item, String? v, String lang) {
    final i = int.tryParse(v ?? '');
    if (i == null || i < 0 || i >= item.options.length) return '-';
    return item.options[i].of(lang);
  }

  // Would you rather -----------------------------------------------------------
  Widget _wyr(BuildContext context, GameSession s, int r, GameItem item, String? pid, String pName, String lang) {
    final mine = _a(r, me, 'answer');
    final theirs = _a(r, pid, 'answer');
    final colors = [AppColors.wine, AppColors.teal];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _prompt(context, item.text(lang)),
      const SizedBox(height: 16),
      for (var i = 0; i < item.options.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _OptionCard(
            label: item.options[i].of(lang),
            color: colors[i % 2],
            letter: String.fromCharCode(65 + i),
            selected: mine?.value == '$i',
            partnerPicked: mine != null && theirs?.value == '$i',
            partnerName: pName,
            youLabel: context.t('you'),
            onTap: mine != null || busy ? null : () => _submit(r, {'answer': '$i'}),
          ),
        ),
      if (mine != null && theirs == null) _waiting(context, pName),
      if (mine != null && theirs != null) ...[
        const SizedBox(height: 4),
        Center(
          child: Pill(mine.value == theirs.value ? context.t('match') : context.t('different'), icon: mine.value == theirs.value ? Icons.favorite : Icons.compare_arrows, color: mine.value == theirs.value ? AppColors.teal : AppColors.gold),
        ),
        _nextButton(context, r, s),
      ],
    ]);
  }

  // Romantic questions ---------------------------------------------------------
  Widget _romantic(BuildContext context, int r, GameItem item, String? pid, String pName, String lang) {
    final mine = _a(r, me, 'answer');
    final theirs = _a(r, pid, 'answer');
    final s = session!;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _prompt(context, item.text(lang)),
      const SizedBox(height: 16),
      if (mine == null) ...[
        TextField(controller: _ctrl(r), maxLines: 4, maxLength: 500, decoration: InputDecoration(labelText: context.t('your_answer'))),
        const SizedBox(height: 8),
        PrimaryButton(label: context.t('submit'), loading: busy, onPressed: () {
          if (_ctrl(r).text.trim().isEmpty) {
            showSnack(context, context.t('v_required'), error: true);
            return;
          }
          _submit(r, {'answer': _ctrl(r).text.trim()});
        }),
      ] else ...[
        _AnswerBubble(who: context.t('you'), text: mine.value, color: AppColors.wine),
        const SizedBox(height: 10),
        if (theirs == null) _waiting(context, pName) else ...[_AnswerBubble(who: pName, text: theirs.value, color: AppColors.teal), _nextButton(context, r, s)],
      ],
    ]);
  }

  // Who knows who better --------------------------------------------------------
  Widget _whoKnows(BuildContext context, int r, GameItem item, String? pid, String pName, String lang) {
    final s = session!;
    final myAns = _a(r, me, 'answer');
    final myGuess = _a(r, me, 'guess');
    final thAns = _a(r, pid, 'answer');
    final thGuess = _a(r, pid, 'guess');
    final submitted = myAns != null && myGuess != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _prompt(context, item.text(lang), color: const Color(0xFF5B4B8A)),
      const SizedBox(height: 16),
      if (!submitted) ...[
        Text(context.t('wk_part1'), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (var i = 0; i < item.options.length; i++)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _PickTile(label: item.options[i].of(lang), selected: _selfPick == i, onTap: () => setState(() => _selfPick = i))),
        const SizedBox(height: 12),
        Text(context.t('wk_part2', {'name': pName}), style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        for (var i = 0; i < item.options.length; i++)
          Padding(padding: const EdgeInsets.only(bottom: 8), child: _PickTile(label: item.options[i].of(lang), selected: _guessPick == i, onTap: () => setState(() => _guessPick = i))),
        const SizedBox(height: 8),
        PrimaryButton(
          label: context.t('submit'),
          loading: busy,
          onPressed: _selfPick == null || _guessPick == null ? null : () => _submit(r, {'answer': '$_selfPick', 'guess': '$_guessPick'}),
        ),
      ] else if (thAns == null || thGuess == null)
        _waiting(context, pName)
      else ...[
        _ResultRow(
          title: context.t('your_guess_about', {'name': pName}),
          line: '${_opt(item, myGuess!.value, lang)}  →  ${_opt(item, thAns.value, lang)}',
          correct: myGuess.value == thAns.value,
        ),
        const SizedBox(height: 10),
        _ResultRow(
          title: context.t('their_guess_about_you', {'name': pName}),
          line: '${_opt(item, thGuess.value, lang)}  →  ${_opt(item, myAns!.value, lang)}',
          correct: thGuess.value == myAns.value,
        ),
        _nextButton(context, r, s),
      ],
    ]);
  }

  // Guess my answer (turn based) -----------------------------------------------
  Widget _guess(BuildContext context, GameSession s, int r, GameItem item, String? pid, String pName, String lang) {
    final askerId = r % 2 == 0 ? s.createdBy : (s.createdBy == me ? pid : s.createdBy);
    final iAsk = askerId == me;
    final guesserId = iAsk ? pid : me;
    final secret = _a(r, askerId, 'answer');
    final ready = _a(r, askerId, 'pick');
    final guess = _a(r, guesserId, 'guess');
    final verdict = _a(r, askerId, 'verdict');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _prompt(context, item.text(lang), color: AppColors.teal),
      const SizedBox(height: 8),
      Center(child: Text(iAsk ? context.t('you_are_thinker') : context.t('you_are_guesser', {'name': pName}), style: const TextStyle(fontWeight: FontWeight.w700))),
      const SizedBox(height: 14),
      if (iAsk) ...[
        if (secret == null) ...[
          TextField(controller: _ctrl(r), maxLength: 80, decoration: InputDecoration(labelText: context.t('secret_answer'))),
          const SizedBox(height: 8),
          PrimaryButton(label: context.t('lock_answer'), icon: Icons.lock, loading: busy, onPressed: () {
            if (_ctrl(r).text.trim().isEmpty) {
              showSnack(context, context.t('v_required'), error: true);
              return;
            }
            _submit(r, {'answer': _ctrl(r).text.trim(), 'pick': 'ready'});
          }),
        ] else if (guess == null) ...[
          _AnswerBubble(who: context.t('your_secret'), text: secret.value, color: AppColors.wine),
          _waiting(context, pName),
        ] else ...[
          _AnswerBubble(who: context.t('your_secret'), text: secret.value, color: AppColors.wine),
          const SizedBox(height: 8),
          _AnswerBubble(who: context.t('guess_by', {'name': pName}), text: guess.value, color: AppColors.teal),
          const SizedBox(height: 14),
          if (verdict == null) ...[
            Text(context.t('was_it_right'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: busy ? null : () => _submit(r, {'verdict': '1'}), icon: const Icon(Icons.check), label: Text(context.t('correct')))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: busy ? null : () => _submit(r, {'verdict': '0'}), icon: const Icon(Icons.close), label: Text(context.t('not_quite')))),
            ]),
          ] else ...[
            Center(child: Pill(verdict.value == '1' ? context.t('correct') : context.t('not_quite'), icon: verdict.value == '1' ? Icons.check : Icons.close, color: verdict.value == '1' ? AppColors.teal : AppColors.gold)),
            _nextButton(context, r, s),
          ],
        ],
      ] else ...[
        if (ready == null)
          _waiting(context, pName)
        else if (guess == null) ...[
          Text(context.t('type_guess'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          TextField(controller: _ctrl(r), maxLength: 80, decoration: InputDecoration(labelText: context.t('your_guess'))),
          const SizedBox(height: 8),
          PrimaryButton(label: context.t('submit'), loading: busy, onPressed: () {
            if (_ctrl(r).text.trim().isEmpty) {
              showSnack(context, context.t('v_required'), error: true);
              return;
            }
            _submit(r, {'guess': _ctrl(r).text.trim()});
          }),
        ] else if (verdict == null) ...[
          _AnswerBubble(who: context.t('your_guess'), text: guess.value, color: AppColors.teal),
          _waiting(context, pName),
        ] else ...[
          _AnswerBubble(who: context.t('your_guess'), text: guess.value, color: AppColors.teal),
          const SizedBox(height: 8),
          _AnswerBubble(who: context.t('their_answer', {'name': pName}), text: secret?.value ?? '-', color: AppColors.wine),
          const SizedBox(height: 10),
          Center(child: Pill(verdict.value == '1' ? context.t('correct') : context.t('not_quite'), icon: verdict.value == '1' ? Icons.check : Icons.close, color: verdict.value == '1' ? AppColors.teal : AppColors.gold)),
          _nextButton(context, r, s),
        ],
      ],
    ]);
  }

  // Truth or dare (turn based) ---------------------------------------------------
  Widget _truthDare(BuildContext context, GameSession s, int r, ContentController content, String? pid, String pName, String lang) {
    final playerId = r % 2 == 0 ? s.createdBy : (s.createdBy == me ? pid : s.createdBy);
    final myTurn = playerId == me;
    final pick = _a(r, playerId, 'pick');
    final done = _a(r, playerId, 'done');
    final truth = content.gameById[s.rounds[r][0]];
    final dare = content.gameById[s.rounds[r].length > 1 ? s.rounds[r][1] : s.rounds[r][0]];
    final isDare = pick?.value == 'dare';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(child: Pill(myTurn ? context.t('your_turn') : context.t('turn_of', {'name': pName}), icon: Icons.person, color: myTurn ? AppColors.wine : AppColors.teal)),
      const SizedBox(height: 16),
      if (pick == null) ...[
        if (myTurn) ...[
          Text(context.t('choose_truth_dare'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: _BigChoice(label: context.t('truth'), icon: Icons.psychology_alt, color: AppColors.teal, onTap: busy ? null : () => _submit(r, {'pick': 'truth'}))),
            const SizedBox(width: 12),
            Expanded(child: _BigChoice(label: context.t('dare'), icon: Icons.local_fire_department, color: const Color(0xFFB9553A), onTap: busy ? null : () => _submit(r, {'pick': 'dare'}))),
          ]),
        ] else
          _waiting(context, pName),
      ] else ...[
        _prompt(context, (isDare ? dare : truth)?.text(lang) ?? '-', color: isDare ? const Color(0xFFB9553A) : AppColors.teal),
        const SizedBox(height: 16),
        if (done == null) ...[
          if (myTurn)
            Row(children: [
              Expanded(child: FilledButton.icon(onPressed: busy ? null : () => _submit(r, {'done': 'done'}), icon: const Icon(Icons.check), label: Text(context.t('did_it')))),
              const SizedBox(width: 10),
              Expanded(child: OutlinedButton.icon(onPressed: busy ? null : () => _submit(r, {'done': 'skip'}), icon: const Icon(Icons.skip_next), label: Text(context.t('skip')))),
            ])
          else
            _waiting(context, pName),
        ] else ...[
          Center(child: Pill(done.value == 'done' ? context.t('did_it') : context.t('skipped'), icon: done.value == 'done' ? Icons.check : Icons.skip_next, color: done.value == 'done' ? AppColors.teal : AppColors.gold)),
          _nextButton(context, r, s),
        ],
      ],
    ]);
  }
}

// ------------------------------------------------------------------ summary
class _Summary extends StatelessWidget {
  final GameSession session;
  final List<GameAnswer> answers;
  final String me;
  final String? partnerId;
  final String partnerName;
  final ContentController content;
  const _Summary({required this.session, required this.answers, required this.me, required this.partnerId, required this.partnerName, required this.content});

  int _count(bool Function(GameAnswer) f) => answers.where(f).length;

  @override
  Widget build(BuildContext context) {
    final total = session.rounds.length;
    final lines = <String>[];
    switch (session.gameType) {
      case 'would_you_rather':
        var match = 0;
        for (var r = 0; r < total; r++) {
          final a = answers.where((x) => x.round == r && x.kind == 'answer').toList();
          if (a.length == 2 && a[0].value == a[1].value) match++;
        }
        lines.add(context.t('summary_matches', {'n': '$match', 'total': '$total'}));
        break;
      case 'who_knows':
        int score(String guesser, String about) {
          var s = 0;
          for (var r = 0; r < total; r++) {
            GameAnswer? g;
            GameAnswer? a;
            for (final x in answers) {
              if (x.round == r && x.userId == guesser && x.kind == 'guess') g = x;
              if (x.round == r && x.userId == about && x.kind == 'answer') a = x;
            }
            if (g != null && a != null && g.value == a.value) s++;
          }
          return s;
        }
        final mine = score(me, partnerId ?? '');
        final theirs = score(partnerId ?? '', me);
        lines.add(context.t('summary_you_score', {'n': '$mine', 'total': '$total'}));
        lines.add(context.t('summary_their_score', {'name': partnerName, 'n': '$theirs', 'total': '$total'}));
        lines.add(mine == theirs ? context.t('summary_tie') : (mine > theirs ? context.t('summary_you_win') : context.t('summary_they_win', {'name': partnerName})));
        break;
      case 'guess_my_answer':
        final right = _count((a) => a.kind == 'verdict' && a.value == '1');
        lines.add(context.t('summary_guessed', {'n': '$right', 'total': '$total'}));
        break;
      case 'truth_or_dare':
        final doneMine = _count((a) => a.kind == 'done' && a.value == 'done' && a.userId == me);
        final doneTheirs = _count((a) => a.kind == 'done' && a.value == 'done' && a.userId != me);
        lines.add(context.t('summary_you_did', {'n': '$doneMine'}));
        lines.add(context.t('summary_they_did', {'name': partnerName, 'n': '$doneTheirs'}));
        break;
      default:
        lines.add(context.t('summary_rounds', {'n': '$total'}));
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.celebration, size: 72, color: AppColors.gold),
          const SizedBox(height: 14),
          Text(context.t('game_over'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16))),
          const SizedBox(height: 24),
          PrimaryButton(
            label: context.t('play_again'),
            icon: Icons.replay,
            onPressed: () async {
              final nav = Navigator.of(context);
              final api = context.read<Api>();
              final rounds = buildRounds(session.gameType, content, total);
              try {
                final s = await api.createSession(session.coupleId, session.gameType, rounds);
                nav.pushReplacement(MaterialPageRoute(builder: (_) => PartnerGameScreen(sessionId: s.id)));
              } catch (e) {
                if (context.mounted) showError(context, e);
              }
            },
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('close'))),
        ]),
      ),
    );
  }
}

// ----------------------------------------------------------------- widgets
class _OptionCard extends StatelessWidget {
  final String label, letter, partnerName, youLabel;
  final Color color;
  final bool selected, partnerPicked;
  final VoidCallback? onTap;
  const _OptionCard({required this.label, required this.letter, required this.color, required this.selected, required this.partnerPicked, required this.partnerName, required this.youLabel, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: selected ? color : color.fade(0.1),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: color, width: selected ? 2.5 : 1),
          ),
          child: Row(children: [
            CircleAvatar(backgroundColor: selected ? Colors.white : color, radius: 16, child: Text(letter, style: TextStyle(color: selected ? color : Colors.white, fontWeight: FontWeight.w800))),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: selected ? Colors.white : null))),
            if (selected) Pill(youLabel, color: Colors.white),
            if (partnerPicked) Padding(padding: const EdgeInsets.only(left: 6), child: Pill(partnerName, color: selected ? Colors.white : color)),
          ]),
        ),
      );
}

class _PickTile extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _PickTile({required this.label, required this.selected, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected ? cs.primary.fade(0.15) : cs.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: selected ? cs.primary : cs.onSurface.fade(0.12), width: selected ? 2 : 1),
        ),
        child: Row(children: [
          Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: selected ? cs.primary : null, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(label)),
        ]),
      ),
    );
  }
}

class _AnswerBubble extends StatelessWidget {
  final String who, text;
  final Color color;
  const _AnswerBubble({required this.who, required this.text, required this.color});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.fade(0.12), borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(who, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 4),
          Text(text, style: const TextStyle(fontSize: 16)),
        ]),
      );
}

class _ResultRow extends StatelessWidget {
  final String title, line;
  final bool correct;
  const _ResultRow({required this.title, required this.line, required this.correct});
  @override
  Widget build(BuildContext context) => AppCard(
        child: Row(children: [
          Icon(correct ? Icons.check_circle : Icons.cancel, color: correct ? AppColors.teal : AppColors.roseGold, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(line),
            ]),
          ),
        ]),
      );
}

class _BigChoice extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;
  const _BigChoice({required this.label, required this.icon, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Stack(children: [
          Positioned.fill(child: CategoryArt(color: color, icon: icon, radius: 24)),
          Container(
            height: 150,
            alignment: Alignment.bottomCenter,
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          ),
        ]),
      );
}
