import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/ocr_parser.dart';

/// On-device text recognition is available on phones only. Elsewhere the
/// certificate text is pasted or typed.
bool get photoReadingSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Takes or picks a photo of a 2307 and returns its text, rebuilt row by row.
/// Null when the user backed out. The photo is read on the device and is not
/// kept by the app.
Future<String?> readCertificatePhoto({required bool camera}) async {
  final picked = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
  );
  if (picked == null) return null;
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(
      InputImage.fromFilePath(picked.path),
    );
    return rebuildRows([
      for (final block in result.blocks)
        for (final line in block.lines)
          OcrFragment(
            line.text,
            left: line.boundingBox.left,
            top: line.boundingBox.top,
            bottom: line.boundingBox.bottom,
          ),
    ]);
  } finally {
    await recognizer.close();
  }
}
