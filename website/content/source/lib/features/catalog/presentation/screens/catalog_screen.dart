import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/design/astr_colors.dart' show AstrColors;
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_nav.dart' show AstrNavBar;
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_search.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../domain/entities/celestial_object.dart';
import '../../domain/entities/celestial_type.dart';
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../providers/catalog_lookup_provider.dart' show catalogueRouteCandidatesProvider;
import '../providers/catalog_notifier.dart';
import '../providers/catalogue_search_provider.dart';
import '../providers/catalogue_visibility_provider.dart';
import '../widgets/family_placeholder.dart';
import '../widgets/object_list_item.dart';

/// The text the Sky Map hands to Objects, and which hand-over it is.
///
/// The text is the raw text from the Map's field, carried in the `/catalog`
/// query as `q` (URI-encoded by the router, never rewritten here). `token` is
/// the hand-over's own mark (`h`), so the same text handed over twice, after
/// the person edited the field in between, still prefills again.
@immutable
class CatalogueHandoff {
  const CatalogueHandoff({required this.text, this.token = ''});

  /// Reads a `/catalog?q=…&h=…` location, or null when it carries no text.
  static CatalogueHandoff? fromUri(Uri uri) {
    final String? text = uri.queryParameters['q'];
    if (text == null || text.trim().isEmpty) return null;
    return CatalogueHandoff(text: text, token: uri.queryParameters['h'] ?? '');
  }

  /// The `/catalog` location that hands [text] over: encoded as a query value, so a space, an
  /// ampersand, a slash or a plus sign in the text arrives as typed.
  static String location(String text, {String token = ''}) =>
      Uri(path: '/catalog', queryParameters: <String, String>{'q': text, if (token.isNotEmpty) 'h': token}).toString();

  final String text;
  final String token;

  @override
  bool operator ==(Object other) => other is CatalogueHandoff && other.text == text && other.token == token;

  @override
  int get hashCode => Object.hash(text, token);
}

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key, this.handoff});

  /// Text handed over from the Sky Map: prefilled and searched as if submitted, with no keyboard.
  final CatalogueHandoff? handoff;

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

/// The Objects screen: one search field, and under it the answer for what is
/// typed. With nothing typed the answer is the Recents ledger, newest first,
/// then every Popular family; the category browse is folded into that.
///
/// With text, the answer is the typed search (docs/catalogue-spec.md section 5):
/// the five family groups in their fixed order, each with its own status and
/// Retry, the scope line that names what was searched, the explicit "Search
/// online" and namespace choices, and "Did you mean" rows that only a tap opens.
class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final TextEditingController _controller = TextEditingController();

  /// The controller the running search belongs to. A rebuilt repository makes a new one.
  CatalogueSearchController? _bound;

  /// The field has focus: with nothing typed, the Recents show under it.
  bool _focused = false;

  /// The online step has been asked for the text in the field (a submit or a hand-over).
  bool _submitted = false;
  String? _announced;

  @override
  void initState() {
    super.initState();
    final CatalogueHandoff? handoff = widget.handoff;
    if (handoff != null) {
      _controller.text = handoff.text;
      _submitted = true;
    }
  }

  @override
  void didUpdateWidget(CatalogScreen old) {
    super.didUpdateWidget(old);
    final CatalogueHandoff? handoff = widget.handoff;
    if (handoff == null || handoff == old.handoff) return;
    // A later hand-over into this retained screen: prefill again, and never raise the keyboard.
    FocusManager.instance.primaryFocus?.unfocus();
    _controller.value = TextEditingValue(text: handoff.text, selection: TextSelection.collapsed(offset: handoff.text.length));
    _submitted = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _runCurrent());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  CatalogueSearchController get _search => ref.read(catalogueSearchControllerProvider.notifier);

  /// Runs the search for the text in the field, and the online step too when it was asked for.
  void _runCurrent() {
    if (!mounted) return;
    // Until Popular has loaded the running search is about to be replaced by a new one: wait for it, so
    // the services are asked once, by the search that stays.
    if (ref.read(catalogueSearchProvider).state != CataloguePopularState.ready) {
      _bound = null;
      return;
    }
    final CatalogueSearchController search = _search..setText(_controller.text);
    if (_submitted) search.submit();
  }

  void _edited(String text) {
    _submitted = false;
    _search.setText(text);
  }

  void _submit(String text) {
    _submitted = true;
    _search.submit();
  }

  /// Opens one object's own detail route. Editing, clearing and ranking never
  /// get here, so none of them can write a visit: the route's entry records it.
  void _open(CatalogueSearchHit hit) {
    // Coming back must not raise the keyboard again.
    FocusManager.instance.primaryFocus?.unfocus();
    // The row the person chose goes to the route as a candidate: it validates and
    // binds it (or refuses it) before any object or visit exists.
    ref.read(catalogueRouteCandidatesProvider).offer(hit.snapshot);
    context.push('/catalog/${Uri.encodeComponent(hit.routeKey)}');
  }

  /// Says a settled online answer once, politely, where the platform has announcements.
  void _announce(CatalogueSearchView view) {
    final String? said = view.announcement;
    if (said == null) {
      _announced = null;
      return;
    }
    if (said == _announced) return;
    _announced = said;
    if (MediaQuery.supportsAnnounceOf(context)) {
      SemanticsService.announce(said, Directionality.of(context));
    }
  }

  @override
  Widget build(BuildContext context) {
    final CatalogueSearch search = ref.watch(catalogueSearchProvider);
    final CatalogueSearchController bound = ref.watch(catalogueSearchControllerProvider.notifier);
    // A rebuilt repository (a new installed release) starts a new search: give it the text in the field.
    if (search.state == CataloguePopularState.ready && !identical(bound, _bound)) {
      final bool first = _bound == null;
      _bound = bound;
      if (_controller.text.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _runCurrent());
      } else if (!first) {
        _submitted = false;
      }
    }
    ref.listen<CatalogueSearchView>(catalogueSearchViewProvider, (CatalogueSearchView? _, CatalogueSearchView next) => _announce(next));
    final CatalogueSearchView view = ref.watch(catalogueSearchViewProvider);
    final CatalogState browse = ref.watch(catalogNotifierProvider);
    final bool searching = _controller.text.trim().isNotEmpty;
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Celestial Objects', subtitle: 'Explore the cosmos'),
        // The header scrolls away; the field and the category tabs stay at the top.
        scrollHeader: true,
        pinned: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AstrSpace.f8, children: <Widget>[
              AstrGlassTextField(
                  label: 'Search the catalogue',
                  hintText: 'Name, ID or designation',
                  icon: TablerIcons.search,
                  controller: _controller,
                  clearable: true,
                  clearIcon: TablerIcons.x,
                  onChanged: _edited,
                  onSubmitted: _submit,
                  unfocusOnTapOutside: true,
                  clearWhenFocused: true,
                  onFocusChanged: (bool focused) {
                    if (mounted) setState(() => _focused = focused);
                  }),
              if (!searching && !_focused)
                AstrChoiceGroup<CelestialType>(
                    scroll: true,
                    choices: CelestialType.values
                        .map((CelestialType t) => AstrChoice<CelestialType>(value: t, label: t.displayName))
                        .toList(),
                    selected: browse.selectedType,
                    onSelected: (CelestialType t) => ref.read(catalogNotifierProvider.notifier).switchCategory(t)),
            ])),
        // With the field focused or holding text the list sits on a dark deep-space gradient that starts and ends on the page's own background colour, so a search reads apart from
        // the category lists. The decoration is always there (empty when unused), so the list is never rebuilt
        // from scratch when it appears.
        body: DecoratedBox(
            decoration: BoxDecoration(
                gradient: searching || _focused ? _searchBackdrop : null),
            child: _body(context, search, view, browse, ref.watch(catalogueSearchControllerProvider).phase)));
  }

  Widget _body(BuildContext context, CatalogueSearch search, CatalogueSearchView view, CatalogState browse, CatalogueSearchPhase phase) {
    switch (search.state) {
      case CataloguePopularState.loading:
        return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
      case CataloguePopularState.failed:
        return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: search.error);
      case CataloguePopularState.ready:
        break;
    }
    if (_controller.text.trim().isEmpty) {
      // A focused empty field offers the Recents; a press inside them is not "outside" the field.
      if (_focused && search.recents.isNotEmpty) {
        return TextFieldTapRegion(
            child: _list(context, <Widget>[
              for (final CatalogueSearchHit hit in search.recents.take(kCatalogueRecentsShown)) _HitRow(hit: hit, onOpen: _open),
            ]));
      }
      return _browse(context, browse);
    }
    // Only what was found: no scope line, no per-source status. A spinner while the services are asked, then
    // the rows, or "No results found".
    final bool busy = phase == CatalogueSearchPhase.searching || phase == CatalogueSearchPhase.waiting;
    final List<Widget> found = <Widget>[
      for (final CatalogueGroupView group in view.groups)
        if (group.hits.isNotEmpty) _group(group),
      if (view.namespaceChoices.isNotEmpty) ..._choices(view),
      if (view.suggestions.isNotEmpty) ..._section('Did you mean', view.suggestions, glyph: true),
    ];
    if (found.isEmpty) {
      if (busy) return _searching(context);
      return _inView(context, view.body == null ? const AstrStatus(kind: AstrStatusKind.empty, title: 'No results found') : _bodyStatus(view.body!));
    }
    return _list(context, <Widget>[...found, if (busy) _searchingMore()]);
  }

  /// Centres [child] in the free space between the search field and the top edge of the nav bar: the body runs
  /// under the bar, so a plain Center would sit lower than the middle of what the person can see. Where that space is
  /// shorter than [child] (a small screen with enlarged text) the child scrolls instead of overflowing; the room under
  /// the bar is the scroll view's own padding, so at the end of the scroll the last line stops above the bar.
  Widget _inView(BuildContext context, Widget child) {
    final double room = AstrNavBar.height + AstrNavBar.bottomGap + MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) => SingleChildScrollView(
            padding: EdgeInsets.only(bottom: room),
            child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight > room ? box.maxHeight - room : 0),
                child: Center(child: child))));
  }

  /// The Astr mark turning, alone on the screen, while nothing has been found yet.
  Widget _searching(BuildContext context) => _inView(
      context,
      Semantics(
          label: 'Searching',
          child: const AstrSpinner(shape: AstrSpinnerShape.logo, logo: AssetImage('assets/icons/astr/logo.png'))));

  /// The same mark under rows that are already there while more may still arrive.
  Widget _searchingMore() => Center(
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AstrSpace.f21),
          child: Semantics(
              label: 'Searching',
              child: const AstrSpinner(shape: AstrSpinnerShape.logo, logo: AssetImage('assets/icons/astr/logo.png')))));

  /// With nothing typed: the objects of the chosen category, as before the search work.
  Widget _browse(BuildContext context, CatalogState state) {
    if (state.isLoading) return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
    if (state.error != null) return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: state.error);
    if (state.objects.isEmpty) return const AstrStatus(kind: AstrStatusKind.empty, title: 'No objects found');
    return ListView.separated(
        padding: AstrScreen.scrollPadding(context).copyWith(top: AstrSpace.f8),
        itemCount: state.objects.length,
        separatorBuilder: (_, __) => const SizedBox(height: AstrSpace.f8),
        itemBuilder: (BuildContext context, int i) => ObjectListItem(
            object: state.objects[i], onTap: () => context.push('/catalog/${state.objects[i].id}')));
  }

  Widget _group(CatalogueGroupView group) =>
      AstrSearchGroup(label: group.label, rows: <Widget>[for (final CatalogueSearchHit hit in group.hits) _HitRow(hit: hit, onOpen: _open, glyph: true)]);

  Widget _bodyStatus(CatalogueBody body) => switch (body.kind) {
        CatalogueBodyKind.noMatch => const AstrStatus(kind: AstrStatusKind.empty, title: 'No results found'),
        CatalogueBodyKind.offline => const AstrStatus(kind: AstrStatusKind.offline, title: 'No connection'),
        CatalogueBodyKind.unavailable => const AstrStatus(kind: AstrStatusKind.unavailable, title: "Couldn't search right now"),
      };

  /// "Choose what 25544 is": one row per namespace that accepts the number, none chosen for the person.
  List<Widget> _choices(CatalogueSearchView view) => <Widget>[
        AstrSectionHeader('Choose what ${view.choiceNumber} is', wrap: true),
        for (final CatalogueNamespaceChoice choice in view.namespaceChoices)
          AstrListRow(
              title: choice.title,
              subtitle: choice.subtitle,
              subtitleMaxLines: null,
              trailingIcon: TablerIcons.chevronRight,
              onPressed: () => _search.chooseNamespace(choice.namespace)),
      ];

  /// One heading and its rows, then the gap before the next section.
  List<Widget> _section(String label, List<CatalogueSearchHit> hits, {bool glyph = false}) => <Widget>[
        AstrSectionHeader(label),
        for (final CatalogueSearchHit hit in hits) _HitRow(hit: hit, onOpen: _open, glyph: glyph),
      ];

  Widget _list(BuildContext context, List<Widget> children) {
    // A heading or a group takes f21 above it, a row f8: the sections stay apart and the
    // rows stay together. One scrolling list, so the keyboard order is the reading order.
    return ListView.builder(
        padding: AstrScreen.scrollPadding(context).copyWith(top: AstrSpace.f8),
        itemCount: children.length,
        itemBuilder: (BuildContext context, int i) {
          final Widget child = children[i];
          if (i == 0) return child;
          final bool apart = child is AstrSectionHeader || child is AstrSearchGroup || child is AstrStatus;
          return Padding(padding: EdgeInsets.only(top: apart ? AstrSpace.f21 : AstrSpace.f8), child: child);
        });
  }
}

/// The gradient behind a focused or typed search: the page's own background colour at both ends, so it has no
/// edge, through the darker deep-space shades. Only existing design-system colours.
final LinearGradient _searchBackdrop = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: <Color>[
    AstrColors.spaceGrey[950]!,
    AstrColors.deepSpace[900]!,
    AstrColors.deepSpace[800]!,
    AstrColors.spaceGrey[950]!,
  ],
  stops: const <double>[0, 0.3, 0.65, 1],
);

/// The most Recents the screen lists, the ledger's own bound.
const int kCatalogueRecentsShown = 40;

IconData _familyGlyph(ObjectFamily family) => switch (family) {
      ObjectFamily.star => TablerIcons.star,
      ObjectFamily.deepSky => TablerIcons.sparkles,
      ObjectFamily.solarSystem => TablerIcons.planet,
      ObjectFamily.smallBody => TablerIcons.comet,
      ObjectFamily.artificialSatellite => TablerIcons.satellite,
      ObjectFamily.constellation => TablerIcons.hierarchy,
    };

/// One search result: the object's name, its designation and kind, and its
/// magnitude when known. A tap opens its detail route. The subtitle wraps: a
/// long designation or a comet fragment is never cut short.
///
/// The identity is drawn at once. The visibility tag under it is the shared
/// result the detail page reads ([catalogueRowTagProvider]), asked only because
/// this row was built: a row that is not on screen asks for nothing. A row
/// with no model (a satellite, a small body, an online result not yet opened)
/// draws no tag.
class _HitRow extends ConsumerWidget {
  const _HitRow({required this.hit, required this.onOpen, this.glyph = false});

  final CatalogueSearchHit hit;
  final ValueChanged<CatalogueSearchHit> onOpen;

  /// A search result is marked by its family's glyph; Recents and the lists are marked by the object's picture. The
  /// two read apart at a glance.
  final bool glyph;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CatalogueRowRef row = CatalogueRowRef(hit.routeKey, hit.family);
    // An object the catalogue holds is drawn by the same row as the category list, so Recents, search results
    // and the lists agree: its picture, its rise and set, its verdict at the end.
    final CelestialObject? object =
        hit.suggestion || glyph ? null : ref.watch(catalogueRowSubjectProvider(row)).valueOrNull?.object;
    if (!glyph && object != null) return ObjectListItem(object: object, onTap: () => onOpen(hit));
    // An identity with no catalogue object (a comet, a satellite found online): the same card, with the family's
    // placeholder picture and its kind under the name.
    final CatalogueVisibilityTag? tag = hit.suggestion ? null : ref.watch(catalogueRowTagProvider(row));
    final String icon = hit.iconPath ?? catalogueFamilyPlaceholder(hit.family, name: hit.name);
    return AstrListRow(
        title: hit.name,
        subtitle: hit.subtitle,
        subtitleMaxLines: null,
        semanticLabel: tag == null ? hit.spoken : '${hit.spoken}, ${tag.label}',
        icon: glyph ? _familyGlyph(hit.family) : null,
        leading: glyph
            ? null
            : Image.asset(icon,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Image.asset(catalogueFamilyPlaceholder(hit.family, name: hit.name), fit: BoxFit.contain)),
        trailing: tag == null || tag.label == kCatalogueBrightnessNotComparable
            ? null
            : ExcludeSemantics(child: AstrPill(tag.label, quiet: tag.quiet, info: tag.quiet, tone: tag.tone)),
        trailingIcon: TablerIcons.chevronRight,
        onPressed: () => onOpen(hit));
  }
}
