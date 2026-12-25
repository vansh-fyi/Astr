import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_search.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/design/astr_widgets.dart';
import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../providers/catalog_lookup_provider.dart' show catalogueRouteCandidatesProvider;
import '../providers/catalogue_search_provider.dart';
import '../providers/catalogue_visibility_provider.dart';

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
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Objects', subtitle: 'Search the catalogue'),
        // The header scrolls away; the field and the scope line stay at the top.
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
                  onSubmitted: _submit),
              AstrScopeLine(view.scopeText, note: view.scopeNote, spokenNote: view.scopeSpokenNote),
            ])),
        body: _body(context, search, view));
  }

  Widget _body(BuildContext context, CatalogueSearch search, CatalogueSearchView view) {
    switch (search.state) {
      case CataloguePopularState.loading:
        return const AstrStatus(kind: AstrStatusKind.loading, title: 'Loading objects');
      case CataloguePopularState.failed:
        return AstrStatus(kind: AstrStatusKind.error, title: 'Objects unavailable', detail: search.error);
      case CataloguePopularState.ready:
        break;
    }
    if (_controller.text.trim().isEmpty) {
      return _list(context, <Widget>[
        if (search.recents.isNotEmpty) ..._section('Recents', search.recents.take(kCatalogueRecentsShown).toList()),
        const AstrSectionHeader('Popular'),
        for (final CatalogueSearchGroup group in search.popular)
          AstrSearchGroup(label: group.label, rows: <Widget>[for (final CatalogueSearchHit hit in group.hits) _HitRow(hit: hit, onOpen: _open)]),
      ]);
    }
    return _list(context, <Widget>[
      for (final CatalogueGroupView group in view.groups) _group(group),
      if (view.body != null) _bodyStatus(view.body!),
      if (view.namespaceChoices.isNotEmpty) ..._choices(view),
      if (view.onlineChoices.isNotEmpty) ..._online(view),
      if (view.suggestions.isNotEmpty) ..._section('Did you mean', view.suggestions),
    ]);
  }

  Widget _group(CatalogueGroupView group) {
    final bool retry = group.retrySourceId != null;
    return AstrSearchGroup(
        label: group.label,
        rows: <Widget>[for (final CatalogueSearchHit hit in group.hits) _HitRow(hit: hit, onOpen: _open)],
        status: group.status,
        statusText: group.statusText,
        spokenStatus: group.spokenStatus,
        retryLabel: group.retryLabel,
        retryBusy: group.retryBusy,
        busyText: group.retryLabel.replaceFirst('Retry', 'Searching'),
        onRetry: retry ? () => _search.retry(group.retrySourceId!) : null);
  }

  Widget _bodyStatus(CatalogueBody body) => AstrStatus(
      kind: switch (body.kind) {
        CatalogueBodyKind.noMatch => AstrStatusKind.empty,
        CatalogueBodyKind.offline => AstrStatusKind.offline,
        CatalogueBodyKind.unavailable => AstrStatusKind.unavailable,
      },
      title: body.title,
      detail: body.detail);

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

  /// "Search online": one row per family, each sending the typed text to its one service when tapped.
  List<Widget> _online(CatalogueSearchView view) => <Widget>[
        const AstrSectionHeader('Search online'),
        for (final CatalogueOnlineChoice choice in view.onlineChoices)
          AstrListRow(
              title: choice.title,
              subtitle: choice.subtitle,
              subtitleMaxLines: null,
              trailingIcon: TablerIcons.world,
              enabled: choice.enabled,
              semanticLabel:
                  '${catalogueFamilyLabel(choice.family)} online search${choice.enabled ? '' : ', not available'}',
              onPressed: choice.enabled ? () => _search.chooseFamily(choice.family) : null),
      ];

  /// One heading and its rows, then the gap before the next section.
  List<Widget> _section(String label, List<CatalogueSearchHit> hits) => <Widget>[
        AstrSectionHeader(label),
        for (final CatalogueSearchHit hit in hits) _HitRow(hit: hit, onOpen: _open),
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
  const _HitRow({required this.hit, required this.onOpen});

  final CatalogueSearchHit hit;
  final ValueChanged<CatalogueSearchHit> onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? icon = hit.iconPath;
    final CatalogueVisibilityTag? tag = hit.suggestion
        ? null
        : ref.watch(
            catalogueRowTagProvider(CatalogueRowRef(hit.routeKey, hit.family)));
    final AstrRowVisibility? visibility = tag == null
        ? null
        : AstrRowVisibility(tag.label,
            window: tag.window, note: tag.note, quiet: tag.quiet);
    return AstrListRow(
        title: hit.name,
        subtitle: hit.subtitle,
        subtitleMaxLines: null,
        // The row is one control: it hears its identity, then its tag and window once.
        semanticLabel:
            visibility == null ? hit.spoken : '${hit.spoken}, ${visibility.heard}',
        icon: icon == null ? _familyGlyph(hit.family) : null,
        leading: icon == null
            ? null
            : Image.asset(icon,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => Icon(_familyGlyph(hit.family))),
        trailing: hit.magnitude == null
            ? null
            : AstrPill('Mag ${hit.magnitude!.toStringAsFixed(1)}'),
        visibility: visibility,
        trailingIcon: TablerIcons.chevronRight,
        onPressed: () => onOpen(hit));
  }
}
