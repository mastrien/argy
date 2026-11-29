import 'package:sqflite/sqflite.dart';

import '../../domain/argy_error.dart';
import 'argy_sqlite_schema.dart';

Future<Database> openArgyDatabase(DatabaseFactory factory, String path) async {
  try {
    final database = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        // ON DELETE CASCADE só vale com a pragma ligada em cada conexão.
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onOpen: initializeArgySqliteSchema,
      ),
    );
    return database;
  } on DatabaseException catch (error) {
    throw ArgyPersistenceError('Falha ao abrir o banco local: $error');
  }
}
