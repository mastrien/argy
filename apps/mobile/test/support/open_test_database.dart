import 'package:argy/adapters/sqlite/open_argy_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> openInMemoryArgyDatabase() async {
  sqfliteFfiInit();
  return openArgyDatabase(databaseFactoryFfi, inMemoryDatabasePath);
}
