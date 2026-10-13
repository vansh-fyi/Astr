import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_list.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../domain/entities/celestial_type.dart';
import '../providers/catalog_notifier.dart';
import '../widgets/object_list_item.dart';

class CatalogScreen extends ConsumerWidget {
  const CatalogScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final CatalogState state = ref.watch(catalogNotifierProvider);
    return AstrScreen(
        header: const AstrScreenHeader(
            title: 'Celestial Objects', subtitle: 'Explore the cosmos'),
        body: Column(spacing: AstrSpace.f13, children: <Widget>[
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: AstrSpace.f21),
              child: AstrChoiceGroup<CelestialType>(
                  scroll: true,
                  choices: CelestialType.values
                      .map((CelestialType t) =>
                          AstrChoice(value: t, label: t.displayName))
                      .toList(),
                  selected: state.selectedType,
                  onSelected: (CelestialType t) => ref
                      .read(catalogNotifierProvider.notifier)
                      .switchCategory(t))),
          Expanded(
              child: state.isLoading
                  ? const AstrStatus(
                      kind: AstrStatusKind.loading, title: 'Loading objects')
                  : state.error != null
                      ? AstrStatus(
                          kind: AstrStatusKind.error,
                          title: 'Objects unavailable',
                          detail: state.error)
                      : state.objects.isEmpty
                          ? const AstrStatus(
                              kind: AstrStatusKind.empty,
                              title: 'No objects found')
                          : ListView.separated(
                              padding: AstrScreen.scrollPadding(context),
                              itemCount: state.objects.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: AstrSpace.f8),
                              itemBuilder: (BuildContext context, int i) =>
                                  ObjectListItem(
                                      object: state.objects[i],
                                      onTap: () => context.push(
                                          '/catalog/${state.objects[i].id}')))),
        ]));
  }
}
