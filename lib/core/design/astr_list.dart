import 'package:flutter/material.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_feedback.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_opacity.dart';
import 'astr_roles.dart';
import 'astr_screen.dart';
import 'astr_spacing.dart';
import 'astr_time.dart';
import 'astr_widgets.dart';

/// Caller-formatted values for one hour; the caller decides which hour is now.
class AstrHour {
  const AstrHour(
      {required this.time,
      required this.cloud,
      required this.temperature,
      required this.wind,
      required this.seeing,
      this.jetStream = '--',
      this.cloudColor,
      this.jetStreamColor,
      this.seeingColor,
      this.now = false});
  final String time;
  final String cloud;
  final String temperature;
  final String wind;

  /// The wind near the jet stream, about 10 km up; `--` when it is not known.
  final String jetStream;
  final String seeing;

  /// Optional tint for the cloud, jet stream and seeing values; null keeps the text colour.
  /// The value text stays, so the tint never carries the meaning alone.
  final Color? cloudColor;
  final Color? jetStreamColor;
  final Color? seeingColor;

  /// The current hour: its row keeps a wash of the accent at [Mag.m4]. No word
  /// marks it, and the row reports no semantic state for it.
  final bool now;
}

/// The hourly forecast as six columns, each as wide as its own words with the
/// free width shared. When they do not fit, as at very large text, the table
/// scrolls sideways and no value is cut. The current hour keeps an
/// accent wash and no word. Empty data is a normal AstrStatus, and numeric
/// readouts use tabular figures.
class AstrHourlyList extends StatelessWidget {
  const AstrHourlyList(
      {super.key,
      required this.hours,
      this.title = 'HOURLY FORECAST',
      this.note});
  final List<AstrHour> hours;
  final String title;
  final String? note;
  @override
  Widget build(BuildContext context) {
    if (hours.isEmpty) {
      return AstrStatus(
          kind: AstrStatusKind.empty,
          title: note ?? 'No hourly forecast for this night');
    }
    final TextStyle values = AstrText.labelMd.copyWith(
        fontFeatures: const <FontFeature>[FontFeature.tabularFigures()]);
    TextStyle tinted(TextStyle style, Color? color) =>
        color == null ? style : style.copyWith(color: color);
    // The row's own padding (f8 by f13) sits in its cells, with f5 between two.
    List<Widget> row(List<(String, TextStyle)> cells) => <Widget>[
          for (final (int i, (String value, TextStyle style)) in cells.indexed)
            Padding(
                padding: EdgeInsetsDirectional.only(
                    top: AstrSpace.f8,
                    bottom: AstrSpace.f8,
                    start: i == 0 ? AstrSpace.f13 : 0,
                    end: i == cells.length - 1 ? AstrSpace.f13 : AstrSpace.f5),
                child: Text(value, style: style)),
        ];
    return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AstrSpace.f8,
        children: <Widget>[
          AstrSectionHeader(title),
          ClipRRect(
              borderRadius: BorderRadius.circular(AstrRadius.f13),
              child: DecoratedBox(
                  decoration: astrGlassSurface(
                      radius: AstrRadius.f13, edge: AstrRoles.hair),
                  child: LayoutBuilder(
                      builder: (BuildContext context, BoxConstraints box) => SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: ConstrainedBox(
                              constraints: BoxConstraints(minWidth: box.maxWidth),
                              child: Table(
                      defaultColumnWidth: const IntrinsicColumnWidth(),
                      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                      children: <TableRow>[
                    TableRow(
                        children: row(<(String, TextStyle)>[
                      for (final String name in const <String>[
                        'TIME',
                        'CLOUD',
                        'TEMP',
                        'WIND',
                        'JET STREAM',
                        'SEEING'
                      ])
                        (name, AstrText.labelSm),
                    ])),
                    for (final AstrHour hour in hours)
                      TableRow(
                          decoration: BoxDecoration(
                              color: hour.now
                                  ? AstrRoles.accent.withValues(alpha: Mag.m4)
                                  : null,
                              border: Border(
                                  top: BorderSide(color: AstrRoles.hair))),
                          children: row(<(String, TextStyle)>[
                            (hour.time, values),
                            (hour.cloud, tinted(values, hour.cloudColor)),
                            (hour.temperature, values),
                            (hour.wind, values),
                            (hour.jetStream, tinted(values, hour.jetStreamColor)),
                            (hour.seeing, tinted(values, hour.seeingColor)),
                          ])),
                  ])))))),
        ]);
  }
}

/// What an Objects row says about tonight (`.app-row-visibility`): the one
/// [label] tag, drawn in the shared [AstrPill], and a separate local viewing
/// [window] drawn as label text, then an optional [note].
///
/// The [label] is one of Excellent, Good, Fair, Poor, Very poor, Not visible or
/// Too cloudy, and the [window] reads "from 21:40" before the window starts and
/// "until 04:02" while it is under way, in the observer's local time; the caller
/// words and times all of it. [note] is a short statement beside the window,
/// such as "Clouds not included" for a clear-sky estimate made without weather.
/// [quiet] is for a state with no verdict yet ("Checking visibility",
/// "Brightness unknown"): the quiet info pill, whose words wrap. The [tone] is
/// optional and null by default, the untoned tag: a caller gives it the tone of
/// its one word-to-tone mapping (the Objects verdict mapping), the slot adds none
/// of its own, and [quiet] ignores it. The word is the meaning and the tone is
/// supplementary, so no meaning rests on a hue and the tag reads the same under
/// Red Mode.
///
/// The drawn words are hidden from assistive technology and the row hears
/// [spoken] once in their place; null hears the label, the window and the note
/// joined with commas, such as "Good, from 21:40".
@immutable
class AstrRowVisibility {
  const AstrRowVisibility(this.label,
      {this.window, this.note, this.quiet = false, this.spoken, this.tone});

  final String label;
  final String? window;
  final String? note;
  final bool quiet;
  final String? spoken;

  /// The tint of the tag's [AstrPill] (see [AstrPill.tone]); null for the
  /// untoned tag. Ignored when [quiet].
  final AstrTone? tone;

  /// What a screen reader hears for the slot.
  String get heard =>
      spoken ??
      <String>[label, if (window != null) window!, if (note != null) note!]
          .join(', ');
}

/// How large the words of an [AstrListRow] are (`.is-text-medium`).
/// The detail is the subtitle and the window and note of the visibility slot.
enum AstrRowText {
  /// The title at step 0 and the detail at step -2.
  regular,

  /// The title at step 0 and the detail at step -1.
  medium;

  /// The muted small label, one type step up when medium.
  TextStyle get _detail => switch (this) {
        regular => AstrText.labelSm,
        medium => AstrText.labelMd.copyWith(color: AstrRoles.muted),
      };
}

/// A row of a list (the `.app-hour` cell roles): plain glass at least
/// [AstrSize.touchTarget] tall, with a leading [icon] or [leading] mark, the
/// [title] and an optional [subtitle], then [trailing], the optional selected
/// pill and a [trailingIcon] at the end.
///
/// The [trailing] widget and the selected pill (when [selectedLabel] is given)
/// sit together at the end and wrap onto a second line, never taking more than
/// [AstrLayout.major] of the row, so the title keeps the rest and nothing
/// overflows at large text.
///
/// With [onPressed] or [onLongPress] it is pressable: hovered, it lifts by 2
/// and glows in its [tone]; pressed, it squeezes to 0.97 and glows
/// (`.app-hour:active`); focused from the keyboard, it shows a ring in its
/// tone; disabled is [Mag.m2]. It never glows at rest. Without callbacks it is
/// a static row: not a button, full strength unless [enabled] is false.
///
/// The [title] shows up to [titleMaxLines] lines (one by default, with an
/// ellipsis); null shows every line, for a name that must never be cut, such as
/// an event name, so at large text the row grows and nothing clips.
///
/// The [subtitle] shows up to [subtitleMaxLines] lines (two by default, with an
/// ellipsis); null shows every line, for a sentence that must never be cut at
/// large text.
///
/// [selected] draws the tone edge and a wash of the tone over the sheen
/// (`.app-hour[aria-pressed="true"]`) and reports the selected state to
/// assistive technology through Semantics, pressable or static. It adds no
/// words of its own: [selectedLabel], null by default, shows a pill only when
/// a screen gives one.
///
/// A [visibility] slot adds the Objects tag under the identity: one pill, a
/// separate local window and an optional note, wrapping at large text, on a line
/// as wide as the row (indented past the leading mark) so a large [trailing]
/// magnitude never narrows it. The row keeps its magnitude and chevron and stays
/// one control that hears the slot once, as part of its name. Null (the default)
/// draws nothing.
///
/// A non-null [expanded] makes the row a disclosure: it reports the expanded
/// state to assistive technology, draws its own chevron (down when closed, up
/// when open) and shows the whole [title] and [subtitle], whatever
/// [subtitleMaxLines] says. [AstrDisclosureRow] composes it with the details.
class AstrListRow extends StatelessWidget {
  const AstrListRow({
    super.key,
    required this.title,
    this.titleMaxLines = 1,
    this.subtitle,
    this.subtitleMaxLines = 2,
    this.icon,
    this.leading,
    this.leadingSize = AstrSize.mark,
    this.trailing,
    this.trailingIcon,
    this.selected = false,
    this.selectedLabel,
    this.tone = AstrTone.deepSpace,
    this.onPressed,
    this.onLongPress,
    this.enabled = true,
    this.semanticLabel,
    this.expanded,
    this.spokenSubtitle,
    this.visibility,
    this.text = AstrRowText.regular,
    this.trailingAtTop = false,
  })  : assert(expanded == null || onPressed != null,
            'a disclosure row is pressable'),
        assert(expanded == null || trailingIcon == null,
            'a disclosure row draws its own chevron');

  final String title;

  /// How many lines the [title] may take: one by default, with an ellipsis.
  /// Null means no limit, so every line shows. A disclosure row always shows
  /// the whole title.
  final int? titleMaxLines;

  /// A second line, up to [subtitleMaxLines] lines, at the small label step.
  final String? subtitle;

  /// How many lines the [subtitle] may take: two by default, with an
  /// ellipsis. Null means no limit, so every line shows.
  final int? subtitleMaxLines;

  /// A glyph at the start, drawn at [AstrSize.icon] in the [tone].
  final IconData? icon;

  /// A mark at the start, held in an [AstrSize.mark] square. Ignored when
  /// [icon] is set.
  final Widget? leading;

  /// The square that holds [leading]: the mark (55) by default, or a smaller
  /// tile edge such as [AstrSpace.f34].
  final double leadingSize;

  /// A widget at the end, such as a value or a pill.
  final Widget? trailing;

  /// A glyph at the very end, such as a chevron, at [AstrSize.iconSmall] in
  /// the muted role.
  final IconData? trailingIcon;
  final bool selected;

  /// Words for a selected row, drawn in a pill at the end. Null (the default)
  /// draws no pill: the tone edge and wash and the Semantics selected state
  /// carry the selection.
  final String? selectedLabel;
  final AstrTone tone;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  /// False draws the row at [Mag.m2] and ignores input.
  final bool enabled;

  /// Accessible name. Leave null when the row's own text names it.
  final String? semanticLabel;

  /// Whether the details this row discloses are shown. Null (the default): the
  /// row discloses nothing.
  final bool? expanded;

  /// Heard instead of [subtitle], for units and compass points in full; null
  /// to hear [subtitle] itself.
  final String? spokenSubtitle;

  /// The visibility tag and local window under the identity; null draws none.
  final AstrRowVisibility? visibility;

  /// How large the row's words are.
  final AstrRowText text;

  /// Whether [trailing] starts on the title's line in place of the row's centre,
  /// for a trailing column whose first line reads with the title.
  final bool trailingAtTop;

  @override
  Widget build(BuildContext context) {
    final bool disclosure = expanded != null;
    final IconData? endIcon = !disclosure
        ? trailingIcon
        : expanded!
            ? TablerIcons.chevronUp
            : TablerIcons.chevronDown;
    final Color c = tone.color;
    final BorderRadius radius = BorderRadius.circular(AstrRadius.f13);
    final BoxDecoration glass = astrGlassSurface(
        radius: AstrRadius.f13, edge: selected ? c : AstrRoles.hair);
    final Gradient? sheen = glass.gradient;
    final BoxDecoration surface = selected && sheen is LinearGradient
        ? glass.copyWith(
            gradient: LinearGradient(
              begin: sheen.begin,
              end: sheen.end,
              colors: <Color>[
                for (final Color s in sheen.colors)
                  Color.alphaBlend(c.withValues(alpha: Mag.m4), s),
              ],
            ),
          )
        : glass;

    Widget cell(AstrPressState state, Duration duration) => AnimatedContainer(
          duration: duration,
          curve: AstrCurves.orbitOut,
          constraints: const BoxConstraints(minHeight: AstrSize.touchTarget),
          padding: const EdgeInsets.symmetric(
              horizontal: AstrSpace.f13, vertical: AstrSpace.f8),
          decoration: surface.copyWith(
            boxShadow: state.active
                ? <BoxShadow>[
                    BoxShadow(
                      color: c,
                      offset: const Offset(0, AstrSpace.f8),
                      blurRadius: AstrSpace.f21,
                      spreadRadius: -AstrSpace.f8,
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            // Content shorter than the row's least height sits on its centre.
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) => Row(
              crossAxisAlignment: trailingAtTop
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              spacing: AstrSpace.f13,
              children: <Widget>[
                if (icon != null)
                  Icon(icon, size: AstrSize.icon, color: c)
                else if (leading != null)
                  SizedBox.square(dimension: leadingSize, child: leading),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(title,
                          maxLines: disclosure ? null : titleMaxLines,
                          overflow: disclosure || titleMaxLines == null
                              ? null
                              : TextOverflow.ellipsis,
                          style: AstrText.heading),
                      if (subtitle != null)
                        Text(subtitle!,
                            semanticsLabel: spokenSubtitle,
                            maxLines: disclosure ? null : subtitleMaxLines,
                            overflow: disclosure || subtitleMaxLines == null
                                ? null
                                : TextOverflow.ellipsis,
                            style: text._detail),
                    ],
                  ),
                ),
                if (trailing != null || (selected && selectedLabel != null))
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: box.maxWidth * AstrLayout.major),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AstrSpace.f13,
                      runSpacing: AstrSpace.f5,
                      children: <Widget>[
                        if (trailing != null) trailing!,
                        if (selected && selectedLabel != null) AstrPill(selectedLabel!),
                      ],
                    ),
                  ),
                if (endIcon != null)
                  Icon(endIcon,
                      size: AstrSize.iconSmall, color: AstrRoles.muted),
              ],
            ),
          ),
              if (visibility != null)
                _visibilitySlot(
                    visibility!,
                    icon != null
                        ? AstrSize.icon + AstrSpace.f13
                        : leading != null
                            ? leadingSize + AstrSpace.f13
                            : 0,
                    text._detail),
            ],
          ),
        );

    if (onPressed == null && onLongPress == null) {
      final Widget still = cell(AstrPressState(enabled: enabled, still: true), Duration.zero);
      return Semantics(
        container: true,
        selected: selected ? true : null,
        label: semanticLabel,
        child: enabled ? still : Opacity(opacity: Mag.m2, child: still),
      );
    }

    final Widget pressable = AstrPressable(
      onPressed: onPressed,
      onLongPress: onLongPress,
      enabled: enabled,
      selected: selected ? true : null,
      semanticLabel: semanticLabel,
      builder: (BuildContext context, AstrPressState state) =>
          TweenAnimationBuilder<double>(
        tween: Tween<double>(end: state.lift(AstrSpace.f2)),
        duration: state.moveDuration,
        curve: AstrCurves.orbitOut,
        builder: (BuildContext context, double dy, Widget? child) =>
            Transform.translate(offset: Offset(0, dy), child: child),
        child: AnimatedScale(
          scale: state.scale,
          duration: state.moveDuration,
          curve: AstrCurves.orbitOut,
          child: AstrFocusRing(
              visible: state.focused,
              color: c,
              radius: radius,
              child: cell(state, state.glowDuration)),
        ),
      ),
    );
    if (!disclosure) return pressable;
    return MergeSemantics(
        child: Semantics(expanded: expanded, child: pressable));
  }
}

/// The slot of a row: the tag, then the window and the note as label text,
/// wrapping at large text. It sits under the identity, as wide as the row and
/// indented past the leading mark ([indent]), so the trailing magnitude and
/// chevron never narrow it. The words are excluded from semantics and heard once.
Widget _visibilitySlot(AstrRowVisibility slot, double indent, TextStyle detail) => Padding(
      padding: EdgeInsetsDirectional.only(top: AstrSpace.f3, start: indent),
      child: Semantics(
        label: slot.heard,
        excludeSemantics: true,
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AstrSpace.f8,
          runSpacing: AstrSpace.f3,
          children: <Widget>[
            AstrPill(slot.label,
                quiet: slot.quiet, info: slot.quiet, tone: slot.tone),
            if (slot.window != null) Text(slot.window!, style: detail),
            if (slot.note != null) Text(slot.note!, style: detail),
          ],
        ),
      ),
    );

/// A list row that shows and hides its [details] in place (`.app-disclosure`),
/// 8 apart: the [AstrListRow], the details while [expanded], then the optional
/// [note]. The caller owns [expanded], so it can keep a row open through an
/// update by giving the row the same key.
///
/// The whole row is the one control: tap, Enter or Space. It is named "Show
/// [detailsName]" or "Hide [detailsName]", followed by its own words, and keeps
/// the keyboard focus when it opens or closes. The details appear at once, so
/// there is no movement to reduce.
///
/// [note] is the one statement about the row, usually an info [AstrPill] that
/// says why a value reads `--:--`. It shows closed and open, under whichever
/// comes last.
class AstrDisclosureRow extends StatelessWidget {
  const AstrDisclosureRow({
    super.key,
    required this.title,
    required this.detailsName,
    required this.expanded,
    required this.onExpandedChanged,
    required this.details,
    this.subtitle,
    this.spokenSubtitle,
    this.note,
    this.tone = AstrTone.deepSpace,
  });

  final String title;
  final String? subtitle;
  final String? spokenSubtitle;

  /// What opens, in the accessible name, such as "pass details for Tue 22 Dec,
  /// 19:41".
  final String detailsName;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final Widget details;
  final Widget? note;
  final AstrTone tone;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AstrSpace.f8,
      children: <Widget>[
        AstrListRow(
          title: title,
          subtitle: subtitle,
          spokenSubtitle: spokenSubtitle,
          expanded: expanded,
          semanticLabel: '${expanded ? 'Hide' : 'Show'} $detailsName',
          tone: tone,
          onPressed: () => onExpandedChanged(!expanded),
        ),
        if (expanded) details,
        if (note != null) Center(child: note),
      ],
    );
  }
}

/// One choice of an [AstrChoiceGroup]: the [value] it stands for, the words
/// on its button and an optional glyph.
@immutable
class AstrChoice<T> {
  const AstrChoice({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// A single choice from a few (`.app-button.is-glass[aria-selected]`): compact
/// glass buttons, 8 apart, each in a 55 hit area, with the [selected] one
/// filled with the [tone] and reported as selected in a mutually exclusive
/// group. A Wrap by default; with [scroll], one horizontally scrolling line
/// (the caller gives the padding).
class AstrChoiceGroup<T> extends StatelessWidget {
  const AstrChoiceGroup({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.scroll = false,
    this.tone = AstrTone.deepSpace,
    this.semanticLabel,
  });

  final List<AstrChoice<T>> choices;

  /// The chosen value; null when nothing is chosen yet.
  final T? selected;
  final ValueChanged<T> onSelected;
  final bool scroll;
  final AstrTone tone;

  /// Accessible name of the group.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final List<Widget> items = <Widget>[
      for (final AstrChoice<T> choice in choices)
        Semantics(
          container: true,
          inMutuallyExclusiveGroup: true,
          child: AstrHitTarget(
            onPressed: () => onSelected(choice.value),
            child: AstrGlassButton(
              label: choice.label,
              icon: choice.icon,
              tone: tone,
              variant: AstrButtonVariant.glass,
              compact: true,
              selected: choice.value == selected,
              onPressed: () => onSelected(choice.value),
            ),
          ),
        ),
    ];

    final Widget group = scroll
        ? SizedBox(
            height: AstrSize.touchTarget,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: items.length,
              separatorBuilder: (BuildContext context, int index) =>
                  const SizedBox(width: AstrSpace.f8),
              itemBuilder: (BuildContext context, int index) => items[index],
            ),
          )
        : Wrap(spacing: AstrSpace.f8, children: items);

    return Semantics(
        container: true,
        explicitChildNodes: true,
        label: semanticLabel,
        child: group);
  }
}

/// A readout cell (`.app-readout > div`): plain glass with a small [label] and
/// an optional [icon] or [badge], the [value] at the title step, a [detail]
/// line, and an optional [meter] (0 to 1) drawn as a lit track or [bars] drawn
/// as rating bars. Loading shows a spinner in place of the value and no meter,
/// bars or badge; unavailable says "Unavailable" with the detail as the reason
/// and no meter, bars or badge; stale keeps the value and shows the detail as
/// its age ("Stale" when none is given). Never glows; only the lit track does.
///
/// [placeholder] is an opt-in for the unavailable state. With it set, the
/// state draws that string (such as `--`) at the title step where the word
/// "Unavailable" is drawn, keeps the [badge], and draws no detail, meter or
/// bars; the reason is then said once by a statement pill under the grid. With
/// it null the unavailable look is unchanged. Making `--` the default for
/// every readout is an owner decision that is not made here.
///
/// [onInfo] is an opt-in [AstrPressable] with a [TablerIcons.infoCircle]
/// glyph in place of the [badge] and [icon]. The [AstrSize.touchTarget]
/// square at the cell's top end leaves the head at its original height.
/// The button is named [infoLabel] within the readout's merged semantics.
/// It shows in every state except loading.
///
/// With [wrap] the label, value and detail take as many lines as they need in
/// place of one or two with an ellipsis, for values that must never be cut at
/// large text. [spokenValue] and [spokenDetail] are heard instead of the words
/// drawn, such as "48 degrees" for "48°".
class AstrReadout extends StatelessWidget {
  const AstrReadout({
    super.key,
    required this.label,
    this.value,
    this.detail,
    this.icon,
    this.badge,
    this.badgeTone,
    this.meter,
    this.bars,
    this.state = AstrDataState.data,
    this.placeholder,
    this.onInfo,
    this.infoLabel,
    this.wrap = false,
    this.spokenValue,
    this.spokenDetail,
    this.largeLabel = false,
    this.centered = false,
  })  : assert(meter == null || (meter >= 0 && meter <= 1),
            'meter is a fraction from 0 to 1'),
        assert(onInfo == null || infoLabel != null,
            'an info button needs a spoken name');

  final String label;
  final String? value;
  final String? detail;
  final IconData? icon;

  /// A compact pill at the end of the head, in place of [icon], such as a zone.
  /// It is as tall as the head's label line, so the card keeps its height.
  /// Hidden while loading, and while unavailable unless a [placeholder] is
  /// set, when the [icon] shows instead.
  final String? badge;

  /// The tint of the [badge] pill (see [AstrPill.tone]); null for the default look.
  final AstrTone? badgeTone;

  /// The lit fraction of the track, 0 to 1. Null draws no track.
  final double? meter;

  /// Lit rating bars, 0 to 5, drawn in place of the [meter] track: bars win
  /// when both are given, and both are hidden while loading or unavailable. The
  /// bars read as "n of 5", so the count never rests on the hue.
  final int? bars;
  final AstrDataState state;

  /// What the unavailable state draws in the value slot, such as `--`. Null
  /// (the default) keeps the word "Unavailable" and the detail.
  final String? placeholder;

  /// Opens the explanation of this value. Null draws no info button.
  final VoidCallback? onInfo;

  /// The info button's spoken name, such as "About air quality". Required with
  /// [onInfo].
  final String? infoLabel;

  /// Show every line of the label, value and detail.
  final bool wrap;

  /// Heard instead of what the value slot draws.
  final String? spokenValue;

  /// Heard instead of [detail].
  final String? spokenDetail;

  /// Draws the label one type step up ([AstrText.labelMd]) for a readout that stands on its own on a page.
  final bool largeLabel;

  /// Centres the label, value and detail in the card.
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final bool loading = state == AstrDataState.loading;
    final bool unavailable = state == AstrDataState.unavailable;
    final bool dashed = unavailable && placeholder != null;
    final double? lit = loading || unavailable ? null : meter;
    final String? note = state == AstrDataState.stale
        ? (detail ?? 'Stale')
        : loading || dashed
            ? null
            : detail;

    final bool info = onInfo != null && !loading;
    final Widget head = Row(
      spacing: AstrSpace.f5,
      children: <Widget>[
        Expanded(
            child: Text(label,
                maxLines: wrap ? null : 1,
                overflow: wrap ? null : TextOverflow.ellipsis,
                textAlign: centered ? TextAlign.center : null,
                style: largeLabel ? AstrText.labelMd.copyWith(color: AstrRoles.muted) : AstrText.labelSm)),
        if (info)
          const SizedBox(
            width: AstrSize.icon,
            height: AstrSpace.f21 - AstrSpace.f1,
          )
        else if (badge != null && !loading && (!unavailable || dashed))
          AstrPill(badge!, compact: true, tone: badgeTone)
        else if (icon != null)
          Icon(icon, size: AstrSize.iconSmall, color: AstrRoles.muted),
      ],
    );
    final Widget cell = Container(
        padding: const EdgeInsets.symmetric(
            horizontal: AstrSpace.f13, vertical: AstrSpace.f8),
        decoration:
            astrGlassSurface(radius: AstrRadius.f13, edge: AstrRoles.hair),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f2,
          children: <Widget>[
            head,
            if (loading)
              Align(alignment: centered ? Alignment.center : Alignment.centerLeft, child: const AstrSpinner())
            else if (unavailable)
              Text(placeholder ?? 'Unavailable',
                  semanticsLabel: spokenValue,
                  maxLines: wrap ? null : 1,
                  overflow: wrap ? null : TextOverflow.ellipsis,
                  textAlign: centered ? TextAlign.center : null,
                  style: AstrText.title)
            else if (value != null)
              Text(value!,
                  semanticsLabel: spokenValue,
                  maxLines: wrap ? null : 1,
                  overflow: wrap ? null : TextOverflow.ellipsis,
                  textAlign: centered ? TextAlign.center : null,
                  style: AstrText.title),
            if (note != null)
              Text(note,
                  semanticsLabel: spokenDetail,
                  maxLines: wrap ? null : 2,
                  overflow: wrap ? null : TextOverflow.ellipsis,
                  textAlign: centered ? TextAlign.center : null,
                  style: AstrText.labelSm),
            if (bars != null && !loading && !unavailable)
              AstrRatingBars(lit: bars!)
            else if (lit != null)
              Semantics(
                value: '${(lit * 100).round()}%',
                child: Container(
                  height: AstrSpace.f5,
                  alignment: Alignment.centerLeft,
                  decoration: ShapeDecoration(
                      shape: const StadiumBorder(), color: AstrRoles.track),
                  child: FractionallySizedBox(
                    widthFactor: lit,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        color: AstrRoles.accent,
                        shadows: AstrRoles.glow,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    if (!info) return MergeSemantics(child: cell);
    return MergeSemantics(child: Stack(children: <Widget>[
      cell,
      PositionedDirectional(
        top: 0,
        end: 0,
        width: AstrSize.touchTarget,
        height: AstrSize.touchTarget,
        child: AstrPressable(
          onPressed: onInfo,
          semanticLabel: infoLabel,
          builder: (BuildContext context, AstrPressState state) => Container(
            // Paint no surface while keeping the full readout target hittable.
            decoration: const BoxDecoration(),
            alignment: AlignmentDirectional.topEnd,
            padding: const EdgeInsetsDirectional.only(
              top: AstrSpace.f8 - AstrSpace.f1,
              end: AstrSpace.f13,
            ),
            child: AstrFocusRing(
              visible: state.focused,
              color: AstrRoles.accent,
              radius: BorderRadius.circular(AstrRadius.f5),
              child: AnimatedScale(
                scale: state.scale,
                duration: state.moveDuration,
                curve: AstrCurves.orbitOut,
                child: Icon(
                  TablerIcons.infoCircle,
                  size: AstrSize.icon,
                  color: state.hovered || state.pressed ? AstrRoles.text : AstrRoles.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    ]));
  }
}

/// A grid of readouts (`.app-readout`: `repeat(auto-fit, minmax(144, 1fr))`,
/// gap 8): as many columns at least [AstrSpace.f144] wide as the width holds,
/// sharing it equally, never more columns than children. Each row's cells are
/// top-aligned.
class AstrReadoutGrid extends StatelessWidget {
  const AstrReadoutGrid({super.key, required this.children});

  final List<Widget> children;

  /// floor((width + 8) / (144 + 8)), clamped to 1 and [count].
  static int columnsFor(double width, int count) {
    if (count < 1) return 1;
    if (!width.isFinite) return count;
    final int fit =
        ((width + AstrSpace.f8) / (AstrSpace.f144 + AstrSpace.f8)).floor();
    return fit.clamp(1, count);
  }

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final int columns = columnsFor(constraints.maxWidth, children.length);
        // Rows of equal Expanded cells, not a Wrap, so rounding never pushes a
        // cell onto the next line.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: AstrSpace.f8,
          children: <Widget>[
            for (int start = 0; start < children.length; start += columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AstrSpace.f8,
                children: <Widget>[
                  for (int i = start; i < start + columns; i++)
                    Expanded(
                        child: i < children.length
                            ? children[i]
                            : const SizedBox.shrink()),
                ],
              ),
          ],
        );
      },
    );
  }
}
