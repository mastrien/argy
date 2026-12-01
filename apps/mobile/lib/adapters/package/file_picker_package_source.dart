import 'package:file_picker/file_picker.dart';

import '../../domain/argy_error.dart';
import '../../services/package_file_picker_port.dart';

final class FilePickerPackageSource implements PackageFilePickerPort {
  const FilePickerPackageSource();

  @override
  Future<String?> pickPackageZip() async {
    try {
      final picked = await FilePicker.pickFiles(
        dialogTitle: 'Escolher pacote de músicas',
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (picked.isEmpty) return null;
      final path = picked.first.path;
      if (path == null) {
        throw const ArgyPersistenceError(
          'Não foi possível acessar o arquivo escolhido.',
        );
      }
      return path;
    } on ArgyError {
      rethrow;
    } on Object catch (error) {
      throw ArgyPersistenceError('Não foi possível abrir o seletor: $error');
    }
  }
}
