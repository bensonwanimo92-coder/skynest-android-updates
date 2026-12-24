import 'dart:io';
import 'dart:typed_data';

import 'package:chuka/main.dart';
import 'package:chuka/reading/reading_hub.dart';
import 'package:chuka/reading/reading_hub_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Pamphlet empty-state selection', () {
    test('offers starter templates only when no notices exist', () {
      expect(shouldOfferPamphletStarterTemplates(totalDocuments: 0), isTrue);
      expect(shouldOfferPamphletStarterTemplates(totalDocuments: 1), isFalse);
      expect(shouldOfferPamphletStarterTemplates(totalDocuments: 4), isFalse);
    });
  });

  group('Reading Hub search empty-state classification', () {
    test('shows a recoverable empty state only for a successful zero-result search', () {
      expect(
        shouldShowReadingSearchNoResults(readingSearchNoResultsMessage),
        isTrue,
      );
      expect(
        shouldShowReadingSearchNoResults('Search could not connect. Check your internet connection and try again.'),
        isFalse,
      );
      expect(shouldShowReadingSearchNoResults(null), isFalse);
    });
  });

  late Directory documentsDirectory;
  late Directory offlineDirectory;

  setUp(() {
    documentsDirectory = Directory.systemTemp.createTempSync('skynest-reading-hub-');
    offlineDirectory = Directory('${documentsDirectory.path}${Platform.pathSeparator}SkyNest Reading');
    offlineDirectory.createSync(recursive: true);
  });

  tearDown(() {
    if (documentsDirectory.existsSync()) documentsDirectory.deleteSync(recursive: true);
  });

  Widget readingHub({List<File> savedFiles = const <File>[], int? previewFileSize}) => MaterialApp(
    home: ReadingHubScreen(storage: _FakeReadingHubStorage(savedFiles, previewFileSize: previewFileSize)),
  );

  Future<void> pumpReadingHubAndWaitForShelf(WidgetTester tester, {List<File> savedFiles = const <File>[], int? previewFileSize}) async {
    // UI-state tests use a deterministic storage fake. Real filesystem behavior,
    // ordering, PDF validation and persistence are covered by storage tests.
    await tester.pumpWidget(readingHub(savedFiles: savedFiles, previewFileSize: previewFileSize));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('SkyNest root widget builds the application shell', (tester) async {
    // Remote photo backdrops are a production enhancement, not a dependency
    // of the application shell. Keep this smoke test fully offline.
    await tester.pumpWidget(const SkynestApp(enableRemoteBackdrops: false));
    await tester.pump();
    expect(find.byType(SkynestApp), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.byType(StartupGate), findsOneWidget);
  });

  testWidgets('Reading Hub exposes original booklets and an empty offline shelf', (tester) async {
    await pumpReadingHubAndWaitForShelf(tester);
    expect(find.text('Reading & Media Hub'), findsOneWidget);

    // The offline shelf is intentionally above the catalogue and visible
    // without navigating to a separate downloads page.
    expect(find.text('My offline downloads'), findsOneWidget);
    expect(find.text('No offline booklets yet'), findsOneWidget);
  });

  testWidgets('Reading Hub lists a saved booklet for offline reading', (tester) async {
    final savedFile = File('${offlineDirectory.path}${Platform.pathSeparator}the_lighthouse_garden.pdf');
    savedFile.writeAsBytesSync(<int>[37, 80, 68, 70, 45, 49, 46, 55]);
    await pumpReadingHubAndWaitForShelf(tester, savedFiles: <File>[savedFile]);

    final savedBooklet = find.widgetWithText(ListTile, 'The Lighthouse Garden');
    expect(savedBooklet, findsOneWidget);
    expect(find.text('Saved on this device · PDF'), findsOneWidget);
  });

  testWidgets('Reading Hub refuses to preview offline PDFs larger than 32 MB', (tester) async {
    // A large logical size avoids creating a 32 MB fixture or depending on
    // filesystem allocation behavior on hosted runners. A tall viewport keeps
    // the shelf tile visible without scroll-loop timing.
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final file = File('${offlineDirectory.path}${Platform.pathSeparator}large_booklet.pdf');
    file.writeAsBytesSync(<int>[37, 80, 68, 70, 45, 49, 46, 55]);

    await pumpReadingHubAndWaitForShelf(tester, savedFiles: <File>[file], previewFileSize: 32 * 1024 * 1024 + 1);
    final tile = find.widgetWithText(ListTile, 'large booklet');
    expect(tile, findsOneWidget);
    // Tap the actual icon target instead of the Tooltip wrapper, whose
    // center can differ from the IconButton hit-test region in test viewports.
    final openIcon = find.descendant(of: tile, matching: find.byIcon(Icons.open_in_new_rounded));
    expect(openIcon, findsOneWidget);
    final openButton = find.ancestor(of: openIcon, matching: find.byType(IconButton));
    expect(openButton, findsOneWidget);
    await tester.tap(openButton);
    await tester.pumpAndSettle();

    expect(find.text('PDF too large to preview'), findsOneWidget);
    expect(
      find.text('This PDF is larger than 32 MB and cannot be previewed inside SkyNest. Try a smaller file.'),
      findsOneWidget,
    );
  });

  testWidgets('Reading Hub category chips reveal the matching booklet shelf', (tester) async {
    await pumpReadingHubAndWaitForShelf(tester);

    final historyChip = find.widgetWithText(ChoiceChip, 'History');
    await tester.scrollUntilVisible(historyChip, 240, scrollable: find.byType(Scrollable).first);
    await tester.tap(historyChip);
    await tester.pump(const Duration(milliseconds: 200));

    final historyBooklet = find.text('History: Reading the Past');
    await tester.scrollUntilVisible(historyBooklet, 240, scrollable: find.byType(Scrollable).first);
    expect(historyBooklet, findsOneWidget);
  });

  group('Pamphlet PDF Downloads export', () {
    final validPdf = Uint8List.fromList(
      <int>[0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x37],
    );

    test('sanitizes the title and passes valid PDF bytes to the writer', () async {
      String? savedName;
      Uint8List? savedBytes;

      await savePamphletPdfToDownloads(
        title: ' Monthly Rent Reminder / July 2026 ',
        bytes: validPdf,
        writer: ({required String name, required Uint8List bytes}) async {
          savedName = name;
          savedBytes = bytes;
        },
      );

      expect(savedName, 'monthly_rent_reminder_july_2026');
      expect(savedBytes, same(validPdf));
    });

    test('uses a safe fallback when the title has no filename characters', () async {
      String? savedName;

      await savePamphletPdfToDownloads(
        title: ' — / ',
        bytes: validPdf,
        writer: ({required String name, required Uint8List bytes}) async {
          savedName = name;
        },
      );

      expect(savedName, 'skynest_pamphlet');
    });

    test('limits the filename to 64 characters', () {
      final title = List<String>.filled(80, 'a').join();
      expect(buildPamphletPdfFileName(title), hasLength(64));
    });

    test('rejects non-PDF bytes without calling the Downloads writer', () async {
      var writerCalled = false;

      await expectLater(
        savePamphletPdfToDownloads(
          title: 'Not a PDF',
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4, 5, 6, 7, 8]),
          writer: ({required String name, required Uint8List bytes}) async {
            writerCalled = true;
          },
        ),
        throwsFormatException,
      );

      expect(writerCalled, isFalse);
    });

    test('rejects unsupported PDF versions', () async {
      await expectLater(
        savePamphletPdfToDownloads(
          title: 'Unsupported',
          bytes: Uint8List.fromList(
            <int>[0x25, 0x50, 0x44, 0x46, 0x2D, 0x33, 0x2E, 0x30],
          ),
          writer: ({required String name, required Uint8List bytes}) async {},
        ),
        throwsFormatException,
      );
    });

    test('reports Downloads writer failures to the caller', () async {
      await expectLater(
        savePamphletPdfToDownloads(
          title: 'Rent notice',
          bytes: validPdf,
          writer: ({required String name, required Uint8List bytes}) async {
            throw StateError('Downloads unavailable');
          },
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

}

class _FakeReadingHubStorage extends ReadingHubStorage {
  _FakeReadingHubStorage(this.files, {this.previewFileSize}) : super();

  final List<File> files;
  final int? previewFileSize;

  @override
  Future<bool> fileExists(File file) async => files.any((saved) => saved.path == file.path);

  @override
  Future<List<File>> listPdfs() async => files;

  @override
  Future<int> fileSize(File file) async => previewFileSize ?? file.length();
}
