import 'package:open_filex/open_filex.dart';

Future<void> openApkFile(String filePath) async {
  await OpenFilex.open(
    filePath,
    type: 'application/vnd.android.package-archive',
  );
}
