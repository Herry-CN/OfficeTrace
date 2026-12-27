import 'package:flutter_test/flutter_test.dart';
import 'package:leadtrace/utils/documents_path_normalizer.dart';

void main() {
  group('DocumentsPathNormalizer', () {
    test('leaves a real documents root unchanged', () {
      final path = r'C:\Users\hearl\Documents';
      expect(DocumentsPathNormalizer.normalizeRoot(path), path);
      expect(DocumentsPathNormalizer.repairedRootOrNull(path), isNull);
    });

    test('strips trailing EchoTrace', () {
      expect(
        DocumentsPathNormalizer.normalizeRoot(
          r'C:\Users\hearl\Documents\EchoTrace',
        ),
        r'C:\Users\hearl\Documents',
      );
    });

    test('strips EchoTrace/<account> selected as documents root', () {
      expect(
        DocumentsPathNormalizer.normalizeRoot(
          r'C:\Users\hearl\Documents\EchoTrace\LyraHerry',
        ),
        r'C:\Users\hearl\Documents',
      );
      expect(
        DocumentsPathNormalizer.repairedRootOrNull(
          r'C:\Users\hearl\Documents\EchoTrace\LyraHerry',
        ),
        r'C:\Users\hearl\Documents',
      );
    });

    test('repairedRootOrNull returns null when already good', () {
      expect(
        DocumentsPathNormalizer.repairedRootOrNull(r'C:\Users\hearl\Documents'),
        isNull,
      );
    });

    test('repairedRootOrNull returns parent for EchoTrace path', () {
      expect(
        DocumentsPathNormalizer.repairedRootOrNull(
          r'C:\Users\hearl\Documents\EchoTrace',
        ),
        r'C:\Users\hearl\Documents',
      );
    });
  });
}
