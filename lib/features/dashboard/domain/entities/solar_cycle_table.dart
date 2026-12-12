/// RED skeleton.
class SolarCycleMonth {
  const SolarCycleMonth({required this.month, required this.f107});
  final String month;
  final double f107;
}

/// RED skeleton.
class SolarCycleTable {
  const SolarCycleTable._(this.issued, this.sourceSha256, this.months);
  factory SolarCycleTable.parse(String json) => const SolarCycleTable._('', '', <SolarCycleMonth>[]);
  final String issued;
  final String sourceSha256;
  final List<SolarCycleMonth> months;
  double? fluxForMonth(DateTime utc) => null;
}
