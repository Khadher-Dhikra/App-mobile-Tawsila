// Finalise le dossier android/ après `flutter create` (à lancer une fois).
//
//   flutter create --platforms=android --org tn.tawsila --project-name tawsila .
//   dart run tools/setup_android.dart
//
// Actions (idempotentes) :
//  - copie les icônes Tawsila dans android/app/src/main/res/mipmap-*/ ;
//  - nom de l'application « Tawsila » ;
//  - permission INTERNET dans le manifeste principal (indispensable en release) ;
//  - trafic HTTP clair autorisé en debug uniquement (émulateurs Firebase) ;
//  - minSdk 23 minimum (exigé par Firebase).
// ignore_for_file: avoid_print
import 'dart:io';

void main() {
  final android = Directory('android');
  if (!android.existsSync()) {
    stderr.writeln(
      'Dossier android/ absent. Lancez d’abord :\n'
      '  flutter create --platforms=android --org tn.tawsila '
      '--project-name tawsila .',
    );
    exit(1);
  }

  // 1. Icônes
  final iconsDir = Directory('tools/android/res');
  for (final dir in iconsDir.listSync().whereType<Directory>()) {
    final name = dir.uri.pathSegments.where((s) => s.isNotEmpty).last;
    final target = Directory('android/app/src/main/res/$name')
      ..createSync(recursive: true);
    File(
      '${dir.path}/ic_launcher.png',
    ).copySync('${target.path}/ic_launcher.png');
  }
  print('✓ Icônes copiées');

  // 2. Manifeste principal
  final main = File('android/app/src/main/AndroidManifest.xml');
  var xml = main.readAsStringSync();
  xml = xml.replaceAll(
    RegExp(r'android:label="[^"]*"'),
    'android:label="Tawsila"',
  );
  if (!xml.contains('android.permission.INTERNET')) {
    xml = xml.replaceFirstMapped(
      RegExp(r'<manifest[^>]*>'),
      (m) =>
          '${m[0]}\n    <uses-permission '
          'android:name="android.permission.INTERNET"/>',
    );
  }
  main.writeAsStringSync(xml);
  print('✓ Manifeste : nom « Tawsila » + permission INTERNET');

  // 3. Manifeste debug : HTTP clair pour les émulateurs Firebase locaux
  final debug = File('android/app/src/debug/AndroidManifest.xml');
  if (debug.existsSync()) {
    var d = debug.readAsStringSync();
    if (!d.contains('usesCleartextTraffic')) {
      if (d.contains('<application')) {
        d = d.replaceFirst(
          '<application',
          '<application android:usesCleartextTraffic="true"',
        );
      } else {
        d = d.replaceFirst(
          '</manifest>',
          '    <application android:usesCleartextTraffic="true"/>\n'
              '</manifest>',
        );
      }
      debug.writeAsStringSync(d);
    }
    print('✓ Debug : trafic clair autorisé (émulateurs uniquement)');
  }

  // 4. minSdk ≥ 23
  for (final path in [
    'android/app/build.gradle.kts',
    'android/app/build.gradle',
  ]) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final g = f.readAsStringSync();
    final kts = path.endsWith('.kts');
    final re = RegExp(r'minSdk\s*=?\s*(flutter\.minSdkVersion|\d+)');
    final m = re.firstMatch(g);
    if (m == null) continue;
    final value = m.group(1)!;
    final current = int.tryParse(value);
    if (current != null && current >= 23) continue;
    final replacement = current == null
        ? (kts
              ? 'minSdk = maxOf(23, flutter.minSdkVersion)'
              : 'minSdk Math.max(23, flutter.minSdkVersion)')
        : (kts ? 'minSdk = 23' : 'minSdk 23');
    f.writeAsStringSync(g.replaceFirst(re, replacement));
    print('✓ minSdk ≥ 23 ($path)');
  }

  print(
    '\nTerminé. Étape suivante : flutterfire configure '
    '--project=<id-projet> --platforms=android',
  );
}
