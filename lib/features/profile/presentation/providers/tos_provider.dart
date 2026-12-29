import 'package:fpdart/src/either.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../../core/error/failure.dart';
import '../../data/repositories/settings_repository.dart';

part 'tos_provider.g.dart';

@riverpod
class TosNotifier extends _$TosNotifier {
  @override
  bool build() {
    return ref.read(settingsRepositoryProvider).getTosAccepted();
  }

  /// Saves the answer. Consent is given only for a [Right]; a [Left] is
  /// returned to the caller, which tells the person (GAP2-3.8A), and the state
  /// stays false.
  Future<Either<Failure, void>> accept() async {
    final Either<Failure, void> result =
        await ref.read(settingsRepositoryProvider).setTosAccepted(true);
    result.fold(
      (Failure failure) {},
      (_) => state = true,
    );
    return result;
  }
}
