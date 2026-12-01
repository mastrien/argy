import '../domain/stats/listening_record.dart';

/// Falhas de armazenamento são lançadas como `ArgyPersistenceError`.
abstract interface class ListeningStatsPort {
  /// Soma `record.listenedMs` ao que já existe para o mesmo dia e a mesma
  /// faixa, e guarda título, autor, origem e categoria mais recentes.
  Future<void> addListening(ListeningRecord record);

  /// Registros de `firstDay` (`AAAA-MM-DD`, inclusive) em diante; `null` traz
  /// todo o histórico.
  Future<List<ListeningRecord>> listFrom(String? firstDay);

  Future<void> clear();
}
