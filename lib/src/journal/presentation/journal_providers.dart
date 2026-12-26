import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers/runtime_providers.dart';
import '../journal_repository.dart';

final journalRepositoryProvider = Provider(
  (ref) => JournalRepository(ref.watch(databaseProvider)),
);
final journalSourcesProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(journalRepositoryProvider).watchSources(),
);
