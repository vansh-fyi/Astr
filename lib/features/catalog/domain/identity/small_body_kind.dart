/// What a small body is called on a screen: a comet, an asteroid or an interstellar object, read from its
/// designation. "Small body" is the family; each of these is one thing a person would say out loud.
///
/// Comets carry `C/`, `P/`, `D/`, `X/` or a periodic number (`73P`, `73P-B`, `253P/PANSTARRS`); an interstellar
/// object carries `1I`, `2I`, `3I`. Everything else (a numbered asteroid, a provisional designation) is an
/// asteroid. The name may carry a trailing popular name in brackets, which is ignored.
String smallBodyKindLabel(String name) {
  final String head = name.trim();
  if (RegExp(r'^[1-9][0-9]{0,3}I(/| |$)').hasMatch(head)) return 'Interstellar object';
  if (RegExp(r'^([CPDX]/|[1-9][0-9]{0,3}[PD](-[A-Z]{1,2})?(/| |$))').hasMatch(head)) return 'Comet';
  return 'Asteroid';
}
