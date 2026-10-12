import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/jpl_astro_engine.dart';
import '../../domain/repositories/i_astro_engine.dart';

/// Positions, magnitudes and the Moon phase on the bundled JPL DE442s kernel.
final Provider<IAstroEngine> astroEngineProvider = Provider<IAstroEngine>((Ref ref) => JplAstroEngine());
