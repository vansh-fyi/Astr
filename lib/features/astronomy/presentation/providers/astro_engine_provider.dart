import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/jpl_astro_engine.dart';
import '../../domain/repositories/i_astro_engine.dart';

/// Positions, magnitudes and the Moon phase on the bundled JPL DE442s kernel.
final Provider<IAstroEngine> astroEngineProvider =
    Provider<IAstroEngine>((Ref ref) => ref.watch(_jplAstroEngineProvider));

final Provider<IQualifiedAstroEngine> qualifiedAstroEngineProvider =
    Provider<IQualifiedAstroEngine>((Ref ref) => ref.watch(_jplAstroEngineProvider));

final Provider<JplAstroEngine> _jplAstroEngineProvider = Provider<JplAstroEngine>((Ref ref) => JplAstroEngine());
