import 'package:flutter/painting.dart';

import 'astr_colors.dart';
import 'astr_opacity.dart';
import 'astr_spacing.dart';
import 'astr_type.dart';

/// Colour roles of the app interface, mirrored from `:root, .app-ui` in
/// `app-ui.css`. Each is a stop from [AstrColors], at a [Mag] step where the
/// CSS mixes one. Screens use these roles and the components, never a stop
/// picked by hand.
abstract final class AstrRoles {
  /// Ink and filled surfaces (`--c-ink`).
  static final Color ink = AstrColors.spaceGrey[950]!;

  /// Headings and primary text (`--c-text`).
  static final Color text = AstrColors.spaceGrey[50]!;

  /// Secondary text (`--c-muted`).
  static final Color muted = AstrColors.spaceGrey[300]!;

  /// Focus, selection and the default tone (`--c-accent`). Never small text.
  static final Color accent = AstrColors.deepSpace[200]!;

  /// Text on the accent (`--c-accent-ink`).
  static final Color accentInk = AstrColors.deepSpace[50]!;

  /// Errors (`--c-error`). Always paired with a label or a mark.
  static final Color error = AstrColors.oxygenAirglow[400]!;

  /// Quiet hairline (`--hair`).
  static final Color hair = text.withValues(alpha: Mag.m6);

  /// Card edge and dividers (`--hair-strong`).
  static final Color hairStrong = text.withValues(alpha: Mag.m5);

  /// Glass fill under the sheen (`--fill`).
  static final Color fill = ink.withValues(alpha: Mag.m1);

  /// Unfilled part of a bar or track (`--track`).
  static final Color track = AstrColors.spaceGrey[500]!.withValues(alpha: Mag.m4);

  /// The glow of buttons, tiles, toggles and lit tracks (`--glow`). Never on a
  /// card, a panel or a graph.
  static final List<BoxShadow> glow = <BoxShadow>[
    BoxShadow(color: text.withValues(alpha: Mag.m3), blurRadius: AstrSpace.f1),
    BoxShadow(color: accent, blurRadius: AstrSpace.f13, offset: const Offset(0, AstrSpace.f1)),
  ];
}

/// Text roles of the app components, mirrored from the `.app-label-sm`,
/// `.app-label-md`, `.app-heading`, `.app-title` and `.app-micro` rules in
/// `app-ui.css`. Component text is Satoshi; body copy is Inter; headings at
/// step 2 and above are Satoshi 700. Size, leading and tracking always come
/// from one [AstrType] step.
abstract final class AstrText {
  static const FontWeight _medium = FontWeight.w500;

  /// Small labels and captions, step -2.
  static final TextStyle labelSm =
      AstrType.style(-2, fontFamily: 'Satoshi').copyWith(fontWeight: _medium, color: AstrRoles.muted);

  /// Labels, step -1.
  static final TextStyle labelMd =
      AstrType.style(-1, fontFamily: 'Satoshi').copyWith(fontWeight: _medium, color: AstrRoles.text);

  /// Component headings and values, step 0.
  static final TextStyle heading =
      AstrType.style(0, fontFamily: 'Satoshi').copyWith(fontWeight: _medium, color: AstrRoles.text);

  /// Component titles, step 1.
  static final TextStyle title =
      AstrType.style(1, fontFamily: 'Satoshi').copyWith(fontWeight: _medium, color: AstrRoles.text);

  /// Tab labels and tags, step -2, taking the colour of its context.
  static final TextStyle micro = AstrType.style(-2, fontFamily: 'Satoshi').copyWith(fontWeight: _medium);

  /// Body copy, step 0, Inter.
  static final TextStyle body = AstrType.style(0).copyWith(fontWeight: FontWeight.w400, color: AstrRoles.text);

  /// A heading at step [n] (2 to 6): Satoshi 700.
  static TextStyle display(int n) {
    assert(n >= 2 && n <= 6, 'Headings are steps 2 to 6');
    return AstrType.style(n).copyWith(fontWeight: FontWeight.w700, color: AstrRoles.text);
  }
}
