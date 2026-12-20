// The Planets and the sky page's ISS viewing example (Phase 17, ISS-03): one
// pass with what the app says about seeing it. It composes components that
// already exist (AstrGlassCard, AstrReadout and AstrPill) and adds no screen
// and no component variant. It reads the app's own IssPass and classifies
// nothing itself.
import 'package:astr/features/catalog/data/services/iss_pass_visibility.dart';
import 'package:astr/features/catalog/domain/services/i_catalogue_observing.dart';
import 'package:flutter/material.dart';

import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// What every unavailable cell shows.
const String issPlaceholder = '--:--';

/// One cell. A null value is unavailable.
typedef IssValue = ({String label, String? value});

/// The cells of one pass and the line below them.
final class IssPassReading {
  const IssPassReading(this.values, this.note);

  final List<IssValue> values;
  final String note;
}

/// To the nearest second. Rounding happens here only, after the app has judged
/// the unrounded times.
String? _clock(DateTime? utc) {
  if (utc == null) return null;
  final DateTime at =
      DateTime.fromMillisecondsSinceEpoch((utc.millisecondsSinceEpoch + 500) ~/ 1000 * 1000, isUtc: true);
  String two(int value) => '$value'.padLeft(2, '0');
  return '${two(at.hour)}:${two(at.minute)}:${two(at.second)} UTC';
}

/// Rounded down, so a pass under 10 degrees never reads 10.0.
String _degrees(double value) => '${((value * 10).floorToDouble() / 10).toStringAsFixed(1)}°';

/// The words for a reason. Exhaustive, so a new reason cannot compile until it
/// has words.
String _words(IssPassReason reason) => switch (reason) {
      IssPassReason.veryLow => 'Very low',
      IssPassReason.inEarthShadow => 'ISS in Earth’s shadow',
      IssPassReason.skyTooBright => 'Sky too bright',
      IssPassReason.noOverlap => 'Sunlight and darkness do not overlap',
    };

/// A likely pass shows its first viewing interval. Any other shows the
/// geometric pass and why, or that it could not be judged.
IssPassReading readIssPass(IssPass pass) {
  final GeometricPass geometric = pass.geometric;
  final IssValue altitude = (label: 'Maximum altitude', value: _degrees(geometric.peakAltitudeDegrees));
  List<IssValue> geometry() => <IssValue>[
        (label: 'Pass starts', value: _clock(geometric.riseUtc)),
        (label: 'Peak', value: _clock(geometric.peakUtc)),
        (label: 'Pass ends', value: _clock(geometric.setUtc)),
        altitude,
      ];
  return switch (pass.visibility) {
    IssLikelyVisible(:final List<IssViewingInterval> intervals) => IssPassReading(
        <IssValue>[
          (label: 'Viewing starts', value: _clock(intervals.first.startUtc)),
          (label: 'Viewing peak', value: _clock(intervals.first.peakUtc)),
          (label: 'Viewing ends', value: _clock(intervals.first.endUtc)),
          // The viewing interval may lie far below the pass maximum.
          (label: 'Highest while viewing', value: _degrees(intervals.first.peakAltitudeDegrees)),
          altitude,
        ],
        <String>[
          'Likely visible',
          if (intervals.first.startUtc == null) 'In progress at window start',
          if (intervals.first.endUtc == null) 'Continues beyond predictions',
          if (intervals.length > 1) '${intervals.length} viewing periods',
          'Brightness unknown',
        ].join(' · '),
      ),
    IssNotLikelyVisible(:final List<IssPassReason> reasons) =>
      IssPassReading(geometry(), reasons.map(_words).join(' · ')),
    IssVisibilityUnknown() => IssPassReading(geometry(), 'Visibility unknown'),
  };
}

/// One pass as a card.
class IssPassExample extends StatelessWidget {
  const IssPassExample({super.key, required this.label, required this.reading});

  /// Which case this is.
  final String label;

  final IssPassReading reading;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: AstrGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AstrSpace.f13,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('International Space Station', style: AstrText.heading),
                  Text(label, style: AstrText.labelSm),
                ],
              ),
              AstrReadoutGrid(
                children: <Widget>[
                  for (final IssValue cell in reading.values)
                    AstrReadout(
                      label: cell.label,
                      value: cell.value,
                      state: cell.value == null ? AstrDataState.unavailable : AstrDataState.data,
                      placeholder: issPlaceholder,
                    ),
                ],
              ),
              AstrPill(reading.note, quiet: true, info: true),
            ],
          ),
        ),
      ),
    );
  }
}
