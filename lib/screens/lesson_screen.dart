import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../content/models.dart';
import '../ui/blocks.dart';
import '../ui/md.dart';
import '../ui/theme.dart';

/// One card at a time. Next first reveals what is left on the card, then
/// slides to the following one. The last page is what to remember.
class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.pack, required this.lesson});
  final Pack pack;
  final Lesson lesson;

  static Route<void> route(Pack pack, Lesson lesson) => MaterialPageRoute(
    builder: (_) => LessonScreen(pack: pack, lesson: lesson),
  );

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  PageController? _pages;
  int _page = 0;

  /// Taps on Next so far, for each card.
  late final _step = List.filled(_cards.length, 0);
  final _answered = <int>{};

  List<LessonCard> get _cards => widget.lesson.cards;
  bool get _atEnd => _page == _cards.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pages != null) return;
    _page = AppScope.of(context).progress.place(widget.lesson.id).clamp(0, _cards.length - 1);
    for (var i = 0; i < _page; i++) {
      _step[i] = _cards[i].steps;
    }
    _pages = PageController(initialPage: _page);
    WidgetsBinding.instance.addPostFrameCallback((_) => _arrived(_page));
  }

  @override
  void dispose() {
    _pages?.dispose();
    super.dispose();
  }

  void _arrived(int page) {
    if (!mounted) return;
    setState(() => _page = page);
    final progress = AppScope.of(context).progress;
    _atEnd ? progress.markRead(widget.lesson.id) : progress.open(widget.lesson.id, card: page);
  }

  void _go(int page) => MediaQuery.disableAnimationsOf(context)
      ? _pages!.jumpToPage(page)
      : _pages!.animateToPage(page, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  void _next() {
    if (_step[_page] < _cards[_page].steps) {
      setState(() => _step[_page]++);
    } else {
      _go(_page + 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pack = widget.pack, lesson = widget.lesson;
    final tone = Palette.of(context).tone(pack.color);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _top(context, tone),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                onPageChanged: _arrived,
                itemCount: _cards.length + 1,
                itemBuilder: (context, i) => i == _cards.length
                    ? _Remember(lesson, tone)
                    : _CardPage(
                        card: _cards[i],
                        pack: pack,
                        step: _step[i],
                        active: i == _page,
                        onAnswered: () => setState(() => _answered.add(i)),
                      ),
              ),
            ),
            _bottom(context, tone),
          ],
        ),
      ),
    );
  }

  Widget _top(BuildContext context, Tone tone) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 4, 20, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Close',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.close, color: p.muted),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Semantics(
              label: _atEnd ? 'Last page' : 'Card ${_page + 1} of ${_cards.length}',
              child: Row(
                children: [
                  for (var i = 0; i < _cards.length; i++)
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 5,
                        margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                        decoration: BoxDecoration(
                          color: i <= _page ? tone.text : p.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottom(BuildContext context, Tone tone) {
    final p = Palette.of(context);
    final text = Theme.of(context).textTheme;
    final all = widget.pack.lessons;
    final after = all.indexOf(widget.lesson) + 1;
    final following = after < all.length ? all[after] : null;
    final skipping = !_atEnd && _cards[_page].blocks.any((b) => b is QuestionBlock) && !_answered.contains(_page);
    final (label, action) = switch (_atEnd) {
      false => (skipping ? 'Skip' : 'Next', _next),
      true when following == null => ('Done', () => Navigator.of(context).pop()),
      true => (
        'Next: ${following!.title}',
        () => Navigator.of(context).pushReplacement(LessonScreen.route(widget.pack, following)),
      ),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Row(
        children: [
          if (_page > 0) ...[
            IconButton.outlined(
              tooltip: 'Previous card',
              style: IconButton.styleFrom(
                fixedSize: const Size(54, 54),
                side: BorderSide(color: p.line, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => _go(_page - 1),
              icon: Icon(Icons.arrow_back, color: p.ink),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: FilledButton(
              style: FilledButton.styleFrom(
                // A question should be answered, so skipping it stays quiet.
                backgroundColor: skipping ? p.card : tone.solid,
                foregroundColor: skipping ? p.muted : Colors.white,
                minimumSize: const Size.fromHeight(54),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: action,
              child: Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium!.copyWith(color: skipping ? p.muted : Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardPage extends StatefulWidget {
  const _CardPage({
    required this.card,
    required this.pack,
    required this.step,
    required this.active,
    required this.onAnswered,
  });
  final LessonCard card;
  final Pack pack;
  final int step;

  /// Animations stand still on cards that have slid away.
  final bool active;
  final VoidCallback onAnswered;

  @override
  State<_CardPage> createState() => _CardPageState();
}

class _CardPageState extends State<_CardPage> with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  /// Answers and animations are still there when you come back.
  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(_CardPage old) {
    super.didUpdateWidget(old);
    if (widget.step != old.step) _showEnd();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// With large text a card can be taller than the screen. What just appeared
  /// is at the bottom.
  void _showEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !_scroll.hasClients || _scroll.position.maxScrollExtent <= 0) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  });

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final card = widget.card;
    final text = Theme.of(context).textTheme;
    final tone = Palette.of(context).tone(widget.pack.color);
    final rows = card.visibleRows(widget.step);
    return TickerMode(
      enabled: widget.active,
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (card.title != null) ...[
              Semantics(header: true, child: Text(card.title!, style: text.headlineMedium)),
              const SizedBox(height: 16),
            ],
            for (final (i, b) in card.blocks.indexed)
              if (rows[i] > 0)
                Appear(
                  key: ValueKey(i),
                  enabled: b.wait,
                  child: Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 18),
                    child: BlockView(
                      b,
                      widget.pack,
                      accent: tone.text,
                      rows: rows[i],
                      onAnswered: (_) {
                        widget.onAnswered();
                        _showEnd();
                      },
                    ),
                  ),
                ),
            if (card.more.isNotEmpty && widget.step >= card.steps)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: tone.text,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    onPressed: () => _more(context, tone),
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    label: const Text('Go deeper'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _more(BuildContext context, Tone tone) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Palette.of(context).page,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, b) in widget.card.more.indexed) ...[
                if (i > 0) const SizedBox(height: 18),
                BlockView(b, widget.pack, accent: tone.text),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _Remember extends StatelessWidget {
  const _Remember(this.lesson, this.tone);
  final Lesson lesson;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Icon(Icons.check_circle, size: 44, color: tone.text),
          ),
          const SizedBox(height: 12),
          Text(lesson.title, style: text.headlineMedium),
          const SizedBox(height: 4),
          Text(
            lesson.remember.isEmpty ? 'Lesson done' : 'Lesson done. What to remember:',
            style: text.bodyMedium!.copyWith(color: Palette.of(context).muted),
          ),
          for (final r in lesson.remember) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: tone.soft, borderRadius: BorderRadius.circular(12)),
              child: Md(r, accent: tone.text),
            ),
          ],
        ],
      ),
    );
  }
}
