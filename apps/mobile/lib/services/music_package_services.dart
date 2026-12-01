import 'audio_file_store_port.dart';
import 'music_package_exporter.dart';
import 'music_package_importer.dart';
import 'package_file_picker_port.dart';

final class MusicPackageServices {
  const MusicPackageServices({
    required this.exporter,
    required this.importer,
    required this.picker,
    required this.files,
  });

  final MusicPackageExporter exporter;
  final MusicPackageImporter importer;
  final PackageFilePickerPort picker;
  final AudioFileStorePort files;
}
