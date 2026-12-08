import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../constants/external_urls.dart';
import '../../../core/design/astr_glass.dart';
import '../../../core/design/astr_list.dart';
import '../../../core/design/astr_roles.dart';
import '../../../core/design/astr_screen.dart';
import '../../../core/design/astr_spacing.dart';
import 'providers/settings_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool redMode = ref.watch(settingsNotifierProvider);
    void toggle() =>
        ref.read(settingsNotifierProvider.notifier).toggleRedMode();
    return AstrScreen(
        header: const AstrScreenHeader(title: 'Settings'),
        scrollHeader: true,
        body: ListView(
            padding: AstrScreen.scrollPadding(context),
            children: <Widget>[
              AstrListRow(
                  title: 'Red Mode',
                  subtitle: 'Preserve night vision',
                  icon: TablerIcons.eye,
                  trailing: AstrHitTarget(
                      onPressed: toggle,
                      child: AstrGlassToggle(
                          value: redMode,
                          label: 'Red Mode',
                          onChanged: (_) => toggle()))),
              const SizedBox(height: AstrSpace.f21),
              AstrListRow(
                  title: 'Locations',
                  icon: TablerIcons.mapPin,
                  trailingIcon: TablerIcons.chevronRight,
                  onPressed: () => context.push('/settings/locations')),
              const SizedBox(height: AstrSpace.f21),
              AstrListRow(
                  title: 'Privacy Policy',
                  icon: TablerIcons.shieldCheck,
                  trailingIcon: TablerIcons.chevronRight,
                  onPressed: () =>
                      launchUrl(Uri.parse(ExternalUrls.privacyPolicy))),
              const SizedBox(height: AstrSpace.f8),
              AstrListRow(
                  title: 'Terms of Service',
                  icon: TablerIcons.fileText,
                  trailingIcon: TablerIcons.chevronRight,
                  onPressed: () =>
                      launchUrl(Uri.parse(ExternalUrls.termsOfService))),
              const SizedBox(height: AstrSpace.f8),
              AstrListRow(
                  title: 'Accreditation',
                  icon: TablerIcons.award,
                  trailingIcon: TablerIcons.chevronRight,
                  onPressed: () =>
                      launchUrl(Uri.parse(ExternalUrls.accreditation))),
              const SizedBox(height: AstrSpace.f21),
              FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (BuildContext context,
                          AsyncSnapshot<PackageInfo> snapshot) =>
                      Center(
                          child: Text(
                              snapshot.hasData
                                  ? 'Astr v${snapshot.data!.version} (${snapshot.data!.buildNumber})'
                                  : 'Astr',
                              style: AstrText.labelSm))),
            ]));
  }
}
