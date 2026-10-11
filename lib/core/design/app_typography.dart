import 'package:flutter/material.dart';

import 'astr_roles.dart';

/// Deprecated bridge to the Astr text roles (docs/next-steps.md A4,
/// Appendix A). Migrate each widget to [AstrText], then delete this file.
@Deprecated('Use AstrText')
abstract final class AppTypography {
  static final TextStyle display = AstrText.display(6);
  static final TextStyle title = AstrText.display(2);
  static final TextStyle heading = AstrText.heading;
  static final TextStyle body = AstrText.body;
  static final TextStyle labelMd = AstrText.labelMd;
  static final TextStyle labelSm = AstrText.labelSm;
  static final TextStyle micro = AstrText.micro.copyWith(color: AstrRoles.muted);
  static final TextStyle nav = AstrText.micro.copyWith(color: AstrRoles.text);
}
