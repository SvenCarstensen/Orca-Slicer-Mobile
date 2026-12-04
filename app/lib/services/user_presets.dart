import 'dart:convert';
import 'dart:io';

/// Local user library, separate from projects and account credentials.
class UserPresets {
  final File file;
  UserPresets(this.file);

  Future<List<Map<String, dynamic>>> read() async {
    if (!await file.exists()) return [];
    return decode(await file.readAsString());
  }

  static List<Map<String, dynamic>> decode(String text) {
    if (text.length > 8 * 1024 * 1024) {
      throw const FormatException('Die Profilbibliothek ist zu groß.');
    }
    final data = jsonDecode(text);
    if (data is! Map ||
        data['version'] != 1 ||
        data['presets'] is! List ||
        (data['presets'] as List).length > 500) {
      throw const FormatException('Ungültige Profilbibliothek.');
    }
    final ids = <String>{};
    return (data['presets'] as List).map((raw) {
      if (raw is! Map ||
          raw['id'] is! String ||
          raw['name'] is! String ||
          (raw['name'] as String).trim().isEmpty ||
          (raw['name'] as String).length > 80 ||
          !['process', 'filament'].contains(raw['kind']) ||
          raw['config'] is! Map ||
          raw['compatible'] is! List ||
          !(raw['compatible'] as List).every((v) => v is String) ||
          !ids.add(raw['id'] as String)) {
        throw const FormatException('Ungültiges Benutzerprofil.');
      }
      final config = Map<String, dynamic>.from(raw['config'] as Map);
      if (config.containsKey('post_process') ||
          config.values.any(
            (v) => v is! String && (v is! List || !v.every((s) => s is String)),
          )) {
        throw const FormatException('Ungültige Profileinstellungen.');
      }
      return <String, dynamic>{
        ...Map<String, dynamic>.from(raw),
        'config': config,
        'user': true,
      };
    }).toList();
  }

  static String encode(List<Map<String, dynamic>> entries) =>
      jsonEncode({'version': 1, 'presets': entries});

  Future<void> write(List<Map<String, dynamic>> entries) async {
    final text = encode(entries);
    decode(text);
    await file.parent.create(recursive: true);
    final temporary = File('${file.path}.partial');
    await temporary.writeAsString(text, flush: true);
    await temporary.rename(file.path);
  }
}
