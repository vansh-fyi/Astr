// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'initialization_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

String _$initializationNotifierHash() =>
    r'1aebaaa02a8eda885b4699d3340762d9d56d7a79';

/// Startup readiness after the bootstrap (D-12–D-15).
///
/// Starts once, when the router first listens, and never from an animation.
/// It begins loading the shared ephemeris kernel (deduplicated by the
/// ephemeris itself, so later astronomy work reuses it) and follows the
/// shared observer's acquisition. Startup is usable as soon as that
/// acquisition is terminal: a resolved place, or a failure that leaves the
/// shell's manual/last-known choice. Sky data, the zone warm-up and weather
/// may still be running; a sky data failure is a limitation, not a block. The
/// OS permission prompt adds no timeout here: only the acquisition's own
/// outcome ends it. Usable latches, so a later refresh cannot send the app
/// back to startup.
///
/// Copied from [InitializationNotifier].
@ProviderFor(InitializationNotifier)
final initializationNotifierProvider =
    NotifierProvider<InitializationNotifier, StartupState>.internal(
  InitializationNotifier.new,
  name: r'initializationNotifierProvider',
  debugGetCreateSourceHash: const bool.fromEnvironment('dart.vm.product')
      ? null
      : _$initializationNotifierHash,
  dependencies: null,
  allTransitiveDependencies: null,
);

typedef _$InitializationNotifier = Notifier<StartupState>;
// ignore_for_file: type=lint
// ignore_for_file: subtype_of_sealed_class, invalid_use_of_internal_member, invalid_use_of_visible_for_testing_member, deprecated_member_use_from_same_package
