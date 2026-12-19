// The Catalogue lookup page's executable example (Phase 15, CAT-05 and CAT-06):
// one object's detail when the network cannot give what was asked. It is a
// composition of components that already exist (AstrGlassCard, AstrReadout,
// AstrPill, AstrBusyAction and AstrStatus) and adds no screen and no component
// variant. It reads the app's own contract type: the data envelope with its
// provenance.
import 'package:astr/core/data/data_envelope.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_installer.dart';
import 'package:astr/features/catalog/data/artifacts/catalogue_manifest.dart';
import 'package:astr/features/catalog/domain/entities/celestial_object.dart';
import 'package:flutter/material.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

import 'astr_feedback.dart';
import 'astr_glass.dart';
import 'astr_layout.dart';
import 'astr_list.dart';
import 'astr_roles.dart';
import 'astr_spacing.dart';
import 'astr_widgets.dart';

/// The one plain line that says why the card is not simply current, and the
/// words of the Retry beside it. [retryLabel] is null when retrying cannot
/// help.
final class CatalogueNote {
  const CatalogueNote(this.text, {this.retryLabel});

  final String text;
  final String? retryLabel;
}

/// What the card says about [envelope], or null when there is nothing to say.
///
/// A usable payload always keeps showing. The note names the release it comes
/// from (the provenance in the envelope), never a fresh time, and a routine
/// state with nothing to explain has no note at all.
///
/// Every install refusal has its own explicit note, with no catch-all, so a new
/// reason cannot compile until it is decided here. Retry is offered only where
/// trying again can plausibly help; a cause that cannot pass offers none.
CatalogueNote? catalogueNote(
    {required DataEnvelope<CelestialObject> envelope,
    CatalogueInstallException? updateFailure,
    bool locallyRetained = false}) {
  final String? release = envelope.provenance?.release;
  final String shown = release == null
      ? 'Showing the bundled catalogue'
      : 'Showing release $release';
  if (updateFailure != null) {
    if (updateFailure.manifestReason ==
            CatalogueManifestReason.clientIncompatible ||
        updateFailure.manifestReason ==
            CatalogueManifestReason.unsupportedSchema) {
      return CatalogueNote('Update needs a newer app · $shown');
    }
    return switch (updateFailure.reason) {
      CatalogueInstallReason.sourceFailed =>
        CatalogueNote('Update interrupted · $shown', retryLabel: 'Retry'),
      CatalogueInstallReason.pointerInvalid ||
      CatalogueInstallReason.manifestHashMismatch ||
      CatalogueInstallReason.manifestRejected ||
      CatalogueInstallReason.lengthMismatch ||
      CatalogueInstallReason.hashMismatch ||
      CatalogueInstallReason.stagingInvalid =>
        CatalogueNote('Update could not be verified · $shown',
            retryLabel: 'Retry'),
      CatalogueInstallReason.lowDisk =>
        CatalogueNote('Free space to update · $shown'),
      CatalogueInstallReason.spaceUnknown =>
        CatalogueNote('Free space could not be checked. '
            'The installed release stays available. · $shown'),
      CatalogueInstallReason.storageFailed => CatalogueNote(
          'Update could not be saved. '
          'The installed release stays available. · $shown',
          retryLabel: 'Retry'),
      CatalogueInstallReason.releaseConflict =>
        CatalogueNote('This release is already installed · $shown'),
      CatalogueInstallReason.readersActive => CatalogueNote(
          'Update paused while the catalogue is in use · $shown',
          retryLabel: 'Retry'),
      CatalogueInstallReason.noRollbackTarget =>
        CatalogueNote('No earlier release is available · $shown'),
      CatalogueInstallReason.rollbackNotOlder =>
        CatalogueNote('That release is newer than the installed one · $shown'),
      CatalogueInstallReason.unknownPack =>
        CatalogueNote('That pack is not in this release · $shown'),
      CatalogueInstallReason.packDependencyMissing =>
        CatalogueNote('That pack needs another pack first · $shown'),
      CatalogueInstallReason.packRequired =>
        CatalogueNote('Another pack needs this one · $shown'),
      CatalogueInstallReason.releaseMismatch =>
        CatalogueNote('That pack is for a different release · $shown'),
      CatalogueInstallReason.noActiveRelease =>
        CatalogueNote('No release is installed yet · $shown'),
    };
  }
  if (envelope.availability == Availability.stale) {
    return CatalogueNote('Update pending · $shown', retryLabel: 'Retry');
  }
  if (envelope.reason == FailureReason.offline) {
    return CatalogueNote('Offline · $shown', retryLabel: 'Retry');
  }
  if (locallyRetained) {
    return CatalogueNote('Detail saved on this device · $shown');
  }
  return null;
}

/// One catalogue object's detail card, or the status that stands in for it.
///
/// The card keeps what the person already has: the name and identifier stay,
/// and the note below says once which release the values come from. While a
/// Retry runs ([retryBusy]) the card is exactly its Loading variant until the
/// answer arrives; nothing here promises a result.
class CatalogueStatusExample extends StatelessWidget {
  const CatalogueStatusExample({
    super.key,
    required this.envelope,
    this.onRetry,
    this.retryBusy = false,
    this.updateFailure,
    this.locallyRetained = false,
    this.evictedObjectName,
  });

  final DataEnvelope<CelestialObject> envelope;

  /// Null draws no Retry.
  final VoidCallback? onRetry;
  final bool retryBusy;
  final CatalogueInstallException? updateFailure;
  final bool locallyRetained;

  /// An independently owned identity note for the detail that was evicted.
  final String? evictedObjectName;

  @override
  Widget build(BuildContext context) {
    final CelestialObject? object = envelope.payload;
    if (object == null) {
      final String? evictedName = evictedObjectName;
      final String? release = envelope.provenance?.release;
      if (evictedName != null) {
        return AstrStatus(
          kind: AstrStatusKind.offline,
          title: '$evictedName detail cleared',
          detail:
              'You can still find it in search. Reconnect to fetch its detail.',
          actionLabel: 'Retry',
          onAction: onRetry,
          actionBusy: retryBusy,
        );
      }
      return switch (envelope.availability) {
        Availability.confirmedAbsence => const AstrStatus(
            kind: AstrStatusKind.empty,
            title: 'Object not found',
            detail: 'A complete catalogue lookup confirmed the absence.',
          ),
        Availability.missingCoverage => AstrStatus(
            kind: AstrStatusKind.offline,
            title: 'Detail unavailable offline',
            detail: release == null
                ? 'The on-device catalogue does not cover this detail.'
                : 'Release $release does not cover this detail on this device.',
          ),
        _ => const AstrStatus(
            kind: AstrStatusKind.unavailable,
            title: 'Catalogue unavailable',
          ),
      };
    }
    final CatalogueNote? note = catalogueNote(
      envelope: envelope,
      updateFailure: updateFailure,
      locallyRetained: locallyRetained,
    );
    final AstrDataState state =
        retryBusy ? AstrDataState.loading : AstrDataState.data;
    final VoidCallback? retry = onRetry;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
        child: AstrGlassCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AstrSpace.f13,
            children: <Widget>[
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(object.name, style: AstrText.heading),
                  Text(object.id, style: AstrText.labelSm),
                ],
              ),
              AstrReadoutGrid(
                children: <Widget>[
                  AstrReadout(
                      label: 'MAGNITUDE',
                      state: state,
                      value: object.magnitude?.toStringAsFixed(2)),
                  AstrReadout(
                      label: 'TYPE',
                      state: state,
                      value: object.type.singularName),
                ],
              ),
              // The note, and a Retry beside it, centred under the cells; the
              // Retry wraps under the pill at large text.
              if (note != null && state == AstrDataState.data)
                Wrap(
                  alignment: WrapAlignment.center,
                  runAlignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AstrSpace.f13,
                  runSpacing: AstrSpace.f13,
                  children: <Widget>[
                    AstrPill(note.text, quiet: true, info: true),
                    if (note.retryLabel != null && retry != null)
                      AstrBusyAction(
                          label: note.retryLabel!,
                          icon: TablerIcons.rotate,
                          onPressed: retry),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
