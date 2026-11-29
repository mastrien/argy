/// Espera uma condição que depende de I/O real (isolates do SQLite), sem
/// confiar em quantos ciclos de microtarefa o relógio da máquina permitiu.
Future<void> waitUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw StateError('Condição não atingida em ${timeout.inSeconds}s.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}
