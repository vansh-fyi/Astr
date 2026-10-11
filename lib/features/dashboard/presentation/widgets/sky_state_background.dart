import 'package:flutter/widgets.dart';

import '../../../../core/design/astr_widgets.dart';
import '../../../../core/engine/models/sky_state.dart';

/// Home's sky picture: the documented [AstrSkyBackground] with the artwork
/// for the night state.
class SkyStateBackground extends StatelessWidget {
  const SkyStateBackground({super.key, required this.skyState});

  final SkyState skyState;

  @override
  Widget build(BuildContext context) => AstrSkyBackground(image: AssetImage(SkyStateAssets.pathFor(skyState)));
}

/// Artwork for each sky state.
abstract final class SkyStateAssets {
  static String pathFor(SkyState state) => switch (state) {
        SkyState.milkyWayVisible => 'assets/img/milky_way.jpg',
        SkyState.starrySkies => 'assets/img/starry_sky.jpg',
        SkyState.planetsVisible => 'assets/img/planets.jpg',
        SkyState.fewStars => 'assets/img/few_stars.jpg',
        SkyState.cloudy => 'assets/img/cloudy.jpg',
        SkyState.tooMuchLight => 'assets/img/excessive_light_pollution.jpg',
      };
}
