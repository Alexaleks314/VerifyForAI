import 'dart:typed_data';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;

import 'ambient_background.dart';
import 'ui_transitions.dart';

const _bg = Color(0xFF0E1729);
const _panel = Color(0xFF111C30);
const _panel2 = Color(0xFF0B1425);
const _line = Color(0xFF24324A);
const _muted = Color(0xFF8793A8);
const _blue = Color(0xFF2862F5);
const _bright = Color(0xFF3975FF);
const _white = Color(0xFFE9EDF5);

/// Image upload screen styled to match the VerifyForAI landing page.
class UploadPage extends StatefulWidget {
  final Uint8List? image;
  final String? fileName;
  final bool isEnglish;
  final int level;

  const UploadPage({
    super.key,
    this.image,
    this.fileName,
    this.isEnglish = true,
    this.level = 2,
  });

  @override
  State<UploadPage> createState() => _UploadPageState();
}

class UploadRouteArguments {
  final Uint8List image;
  final String fileName;
  final bool isEnglish;
  final int level;

  const UploadRouteArguments({
    required this.image,
    required this.fileName,
    required this.isEnglish,
    required this.level,
  });
}

class _UploadPageState extends State<UploadPage> {
  late bool _isEnglish;
  Uint8List? _image;
  String? _fileName;
  bool _checking = false;
  bool _dragging = false;
  bool? _metadataFound;
  List<String> _identifiedModels = const [];
  double? _aiProbability;
  bool _visualSkipped = false;
  String? _analysisError;
  late int _level;

  @override
  void initState() {
    super.initState();
    _isEnglish = widget.isEnglish;
    _image = widget.image;
    _fileName = widget.fileName;
    _level = widget.level;
  }

  String t(String english, String russian) => _isEnglish ? english : russian;

  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (!mounted || result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null) return;
    _setImage(bytes, file.name);
  }

  void _setImage(Uint8List bytes, String name) {
    final extension = name.contains('.')
        ? name.split('.').last.toLowerCase()
        : '';
    if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      setState(
        () => _analysisError = t(
          'Choose a JPG, PNG, or WEBP image.',
          'Выберите изображение JPG, PNG или WEBP.',
        ),
      );
      return;
    }
    if (bytes.isEmpty || bytes.length > 20 * 1024 * 1024) {
      setState(
        () => _analysisError = t(
          'Image must be 20 MB or smaller.',
          'Размер изображения не должен превышать 20 МБ.',
        ),
      );
      return;
    }
    setState(() {
      _image = bytes;
      _fileName = name;
      _metadataFound = null;
      _identifiedModels = const [];
      _aiProbability = null;
      _visualSkipped = false;
      _analysisError = null;
    });
  }

  Future<void> _handleDrop(DropDoneDetails details) async {
    if (details.files.isEmpty) return;
    final file = details.files.first;
    final extension = file.name.contains('.')
        ? file.name.split('.').last.toLowerCase()
        : '';
    if (!{'jpg', 'jpeg', 'png', 'webp'}.contains(extension)) {
      if (mounted) {
        setState(
          () => _analysisError = t(
            'Choose a JPG, PNG, or WEBP image.',
            'Выберите изображение JPG, PNG или WEBP.',
          ),
        );
      }
      return;
    }
    if (await file.length() > 20 * 1024 * 1024) {
      if (mounted) {
        setState(
          () => _analysisError = t(
            'Image must be 20 MB or smaller.',
            'Размер изображения не должен превышать 20 МБ.',
          ),
        );
      }
      return;
    }
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    _setImage(bytes, file.name);
  }

  Future<void> _checkImage() async {
    if (_image == null || _checking) return;
    setState(() {
      _checking = true;
      _analysisError = null;
      _metadataFound = null;
      _identifiedModels = const [];
      _aiProbability = null;
      _visualSkipped = false;
    });
    try {
      final request =
          http.MultipartRequest(
              'POST',
              Uri.parse('http://localhost:8001/analyze?level=$_level'),
            )
            ..files.add(
              http.MultipartFile.fromBytes(
                'image',
                _image!,
                filename: _fileName ?? 'image.png',
              ),
            );
      final streamed = await request.send();
      final response = await http.Response.fromStream(streamed);
      final responseText = response.body.trim();
      dynamic payload;
      if (responseText.isNotEmpty) {
        try {
          payload = jsonDecode(responseText);
        } on FormatException {
          if (response.statusCode < 200 || response.statusCode >= 300) {
            throw Exception(
              'Server returned HTTP ${response.statusCode}: $responseText',
            );
          }
          throw Exception(
            'Server returned an invalid response (HTTP ${response.statusCode}). '
            'Check that the Python API is running at http://localhost:8001.',
          );
        }
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final detail = payload is Map ? payload['detail'] : null;
        throw Exception(
          detail ?? 'Server returned HTTP ${response.statusCode}.',
        );
      }
      if (payload is! Map || !payload.containsKey('result')) {
        throw Exception(
          'Server returned an empty or unexpected response (HTTP ${response.statusCode}). '
          'Check that the Python API is running at http://localhost:8001.',
        );
      }
      final result = payload['result'];
      if (result is! List || result.isEmpty || result.first is! bool) {
        throw Exception('The server returned an unexpected analysis result.');
      }
      if (_level == 2 &&
          (result.length < 2 ||
              (result[0] == true ? result[1] != null : result[1] is! num))) {
        throw Exception('The server did not return the level 2 visual score.');
      }
      final models = result.length > 2 && result[2] is List
          ? (result[2] as List).whereType<String>().toList(growable: false)
          : const <String>[];
      setState(() {
        _metadataFound = result[0] as bool;
        _identifiedModels = models;
        _visualSkipped = _level == 2 && result[0] == true;
        _aiProbability = _level == 2 && result[1] is num
            ? (result[1] as num).toDouble()
            : null;
      });
    } catch (error) {
      if (mounted) setState(() => _analysisError = error.toString());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _toggleLanguage() => setState(() => _isEnglish = !_isEnglish);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: softFadeScaleTransition,
                child: KeyedSubtree(
                  key: ValueKey('upload-header-$_isEnglish'),
                  child: _header(),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 22,
                    vertical: 48,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: softFadeScaleTransition,
                        child: Column(
                          key: ValueKey(_isEnglish),
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _eyebrow(
                              t('IMAGE VERIFICATION', 'ПРОВЕРКА ИЗОБРАЖЕНИЯ'),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              t('Upload an image', 'Загрузите изображение'),
                              style: const TextStyle(
                                color: _white,
                                fontSize: 42,
                                height: 1.1,
                                letterSpacing: -1,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 650),
                              child: Text(
                                t(
                                  'Check an image for signs of AI generation. You’ll get an estimate with context, not a definitive verdict.',
                                  'Проверьте изображение на признаки генерации ИИ. Вы получите оценку с пояснениями, а не окончательный вердикт.',
                                ),
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 14,
                                  height: 1.65,
                                ),
                              ),
                            ),
                            const SizedBox(height: 32),
                            LayoutBuilder(
                              builder: (context, box) {
                                final stacked = box.maxWidth < 760;
                                final uploader = Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    _uploadPanel(),
                                    _analysisResultsPanel(),
                                  ],
                                );
                                final guidance = _guidancePanel();
                                if (stacked) {
                                  return Column(
                                    children: [
                                      uploader,
                                      const SizedBox(height: 18),
                                      guidance,
                                      const SizedBox(height: 12),
                                      _checkButton(),
                                    ],
                                  );
                                }
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(flex: 7, child: uploader),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      flex: 4,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          guidance,
                                          const SizedBox(height: 16),
                                          _checkButton(),
                                        ],
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 28),
                            _privacyNote(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() => Container(
    height: 72,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: _line, width: .7)),
    ),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1440),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Row(
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: SvgPicture.asset('assets/logo.svg'),
                  ),
                  const SizedBox(width: 9),
                  const Text(
                    'VerifyForAI',
                    style: TextStyle(color: _white, fontSize: 17),
                  ),
                ],
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.arrow_back, size: 16),
                label: Text(t('Back to home', 'На главную')),
                style: TextButton.styleFrom(foregroundColor: _muted),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: _toggleLanguage,
                borderRadius: BorderRadius.circular(5),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1B2B48),
                    border: Border.all(color: _line),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.language, color: _bright, size: 16),
                      const SizedBox(width: 7),
                      Text(
                        _isEnglish ? 'EN' : 'RU',
                        style: const TextStyle(
                          color: _white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _uploadPanel() => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: _panel,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(12),
      boxShadow: const [
        BoxShadow(
          color: Color(0x22000000),
          blurRadius: 25,
          offset: Offset(0, 12),
        ),
      ],
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t('Choose an image', 'Выберите изображение'),
                style: const TextStyle(
                  color: _white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            _tag(t('FREE CHECK', 'БЕСПЛАТНО')),
          ],
        ),
        const SizedBox(height: 18),
        DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (details) async {
            setState(() => _dragging = false);
            await _handleDrop(details);
          },
          child: InkWell(
            onTap: _pickImage,
            borderRadius: BorderRadius.circular(8),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 285),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _dragging
                    ? const Color(0xFF14264A)
                    : const Color(0xFF0D172A),
                border: Border.all(color: _bright, width: _dragging ? 2 : 1),
                borderRadius: BorderRadius.circular(8),
                boxShadow: _dragging
                    ? [
                        BoxShadow(
                          color: _bright.withValues(alpha: 0.28),
                          blurRadius: 22,
                          spreadRadius: 1,
                        ),
                      ]
                    : const [],
              ),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: softFadeScaleTransition,
                child: _image == null
                    ? KeyedSubtree(
                        key: const ValueKey('empty-upload'),
                        child: _emptyUploadState(),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('selected-upload'),
                        child: _selectedImageState(),
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 15),
        Row(
          children: [
            const Icon(Icons.image_outlined, color: _muted, size: 15),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                t(
                  'JPG, PNG or WEBP · up to 20 MB',
                  'JPG, PNG или WEBP · до 20 МБ',
                ),
                style: const TextStyle(color: _muted, fontSize: 11),
              ),
            ),
            if (_image != null)
              TextButton(
                onPressed: () => setState(() {
                  _image = null;
                  _fileName = null;
                  _metadataFound = null;
                  _identifiedModels = const [];
                  _aiProbability = null;
                  _visualSkipped = false;
                  _analysisError = null;
                }),
                child: Text(
                  t('Remove', 'Удалить'),
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _emptyUploadState() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Container(
        width: 58,
        height: 58,
        decoration: BoxDecoration(
          color: const Color(0xFF1B2B48),
          borderRadius: BorderRadius.circular(13),
        ),
        child: const Icon(
          Icons.cloud_upload_outlined,
          color: _bright,
          size: 28,
        ),
      ),
      const SizedBox(height: 18),
      Text(
        _dragging
            ? t('Release to add image', 'Отпустите, чтобы добавить изображение')
            : t('Drag your image here', 'Перетащите изображение сюда'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: _white,
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 7),
      Text(
        t('or browse files on your device', 'или выберите файл на устройстве'),
        textAlign: TextAlign.center,
        style: const TextStyle(color: _muted, fontSize: 12),
      ),
      const SizedBox(height: 18),
      ElevatedButton.icon(
        onPressed: _pickImage,
        icon: const Icon(Icons.add, size: 17),
        label: Text(t('Select image', 'Выбрать изображение')),
        style: ElevatedButton.styleFrom(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
        ),
      ),
    ],
  );

  Widget _selectedImageState() => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(7),
        child: Image.memory(_image!, height: 185, fit: BoxFit.contain),
      ),
      const SizedBox(height: 13),
      Text(
        _fileName ?? t('Image selected', 'Изображение выбрано'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _white, fontSize: 13),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: _pickImage,
        icon: const Icon(Icons.refresh, size: 16),
        label: Text(
          t('Choose a different image', 'Выбрать другое изображение'),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _white,
          side: const BorderSide(color: _line),
        ),
      ),
    ],
  );

  Widget _guidancePanel() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: _panel2,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _eyebrow(t('HOW IT WORKS', 'КАК ЭТО РАБОТАЕТ')),
        const SizedBox(height: 20),
        _step(
          '01',
          t('Upload', 'Загрузите'),
          t(
            'Choose the original image when possible.',
            'По возможности выберите оригинал изображения.',
          ),
        ),
        _step(
          '02',
          t('Review signals', 'Изучите признаки'),
          t(
            'See which visual patterns informed the estimate.',
            'Посмотрите, какие визуальные признаки повлияли на оценку.',
          ),
        ),
        _step(
          '03',
          t('Use context', 'Учитывайте контекст'),
          t(
            'Treat the result as one clue, not a final verdict.',
            'Используйте результат как один из факторов, а не окончательный вердикт.',
          ),
        ),
      ],
    ),
  );

  Widget _checkButton() => SizedBox(
    width: double.infinity,
    child: ElevatedButton(
      onPressed: _image == null || _checking ? null : _checkImage,
      style: ElevatedButton.styleFrom(
        backgroundColor: _blue,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 25),
      ),
      child: _checking
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(t('Check', 'Проверить'), style: TextStyle(fontSize: 20)),
    ),
  );

  Widget _analysisResultsPanel() {
    final hasResults =
        _analysisError != null ||
        _metadataFound != null ||
        _aiProbability != null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: softFadeScaleTransition,
      child: hasResults
          ? _analysisResultsContent()
          : const SizedBox.shrink(key: ValueKey('no-analysis-results')),
    );
  }

  Widget _analysisResultsContent() => Container(
    key: ValueKey(
      'analysis-${_analysisError ?? '$_level-$_metadataFound-$_aiProbability-$_visualSkipped-${_identifiedModels.join('|')}'}',
    ),
    margin: const EdgeInsets.only(top: 16),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: _panel2,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(12),
    ),
    child: _analysisError != null
        ? Text(
            _analysisError!,
            style: const TextStyle(color: Colors.red, fontSize: 13),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _eyebrow(t('CHECK RESULTS', 'РЕЗУЛЬТАТЫ ПРОВЕРКИ')),
                  ),
                  _tag(t('LEVEL $_level', 'УРОВЕНЬ $_level')),
                ],
              ),
              const SizedBox(height: 16),
              _overallAssessment(),
              const SizedBox(height: 18),
              _resultRow(
                t('Metadata analysis', 'Проверка метаданных'),
                _metadataFound == true
                    ? t('AI signal found', 'Найдены признаки ИИ')
                    : t('No AI signal found', 'Признаки ИИ не найдены'),
                positive: _metadataFound == true,
              ),
              if (_metadataFound == true) ...[
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 2),
                  child: Text(
                    _identifiedModels.isNotEmpty
                        ? t(
                            'AI model identified in metadata: ${_identifiedModels.join(', ')}',
                            'Модель ИИ, указанная в метаданных: ${_identifiedModels.join(', ')}',
                          )
                        : t(
                            'AI signal found; the specific model is not identified in the metadata.',
                            'Найден сигнал ИИ; конкретная модель в метаданных не указана.',
                          ),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
              if (_level == 2 &&
                  (_aiProbability != null || _visualSkipped)) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 13),
                  child: Divider(color: _line, height: 1),
                ),
                _resultRow(
                  t(
                    'Visual classifier estimate',
                    'Оценка визуального классификатора',
                  ),
                  _visualSkipped
                      ? t(
                          'Skipped; metadata already indicates AI',
                          'Пропущена: метаданные уже указывают на ИИ',
                        )
                      : '${(_aiProbability! * 100).toStringAsFixed(1)}%',
                  positive: _visualSkipped || _aiProbability! >= 0.5,
                ),
                if (!_visualSkipped) ...[
                  const SizedBox(height: 8),
                  Text(
                    t(
                      'Estimated AI-generation likelihood; this is not proof.',
                      'Оценка вероятности генерации ИИ, а не доказательство.',
                    ),
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 11,
                      height: 1.45,
                    ),
                  ),
                ],
              ],
            ],
          ),
  );

  Widget _overallAssessment() {
    final metadataFound = _metadataFound == true;
    final visualLikelyAi = _aiProbability != null && _aiProbability! >= 0.5;
    final headline = metadataFound
        ? t('AI intervention indicated', 'Указано вмешательство ИИ')
        : _level == 1
        ? t(
            'No AI metadata signal found',
            'Признаки ИИ в метаданных не найдены',
          )
        : visualLikelyAi
        ? t('Likely AI-generated', 'Вероятно, создано ИИ')
        : t(
            'No strong visual AI signal',
            'Сильных визуальных признаков ИИ нет',
          );
    final detail = metadataFound
        ? _level == 2
              ? t(
                  'Metadata signal found; visual analysis was skipped.',
                  'Найден сигнал в метаданных; визуальный анализ пропущен.',
                )
              : t(
                  'An AI-related signal was found in the metadata.',
                  'В метаданных найден признак, связанный с ИИ.',
                )
        : _level == 1
        ? t(
            'Level 1 checks metadata only.',
            'Уровень 1 проверяет только метаданные.',
          )
        : t(
            'Visual estimate is a signal, not proof.',
            'Визуальная оценка — это признак, а не доказательство.',
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: _blue.withValues(alpha: 0.12),
        border: Border.all(color: _blue.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        children: [
          Icon(
            metadataFound || visualLikelyAi
                ? Icons.warning_amber_rounded
                : Icons.info_outline,
            color: metadataFound || visualLikelyAi
                ? const Color(0xFFFFC266)
                : _bright,
            size: 23,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t('OVERALL ASSESSMENT', 'ИТОГОВАЯ ОЦЕНКА'),
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 9,
                    letterSpacing: .9,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  headline,
                  style: const TextStyle(
                    color: _white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  detail,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _resultRow(String label, String value, {required bool positive}) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              label,
              style: const TextStyle(color: _white, fontSize: 13, height: 1.4),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: positive
                      ? const Color.fromARGB(255, 228, 28, 28)
                      : const Color.fromARGB(234, 6, 204, 95),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  height: 1.4,
                ),
              ),
            ),
          ),
        ],
      );

  Widget _step(String number, String title, String body) => Padding(
    padding: const EdgeInsets.only(bottom: 19),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          number,
          style: const TextStyle(
            color: _bright,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                body,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _privacyNote() => Container(
    padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(
      color: _panel,
      border: Border.all(color: _line),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline, color: _bright, size: 17),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            t(
              'Only upload images you have permission to use. Results are estimates and can be wrong. Review the image source and broader context before making important decisions.',
              'Загружайте только изображения, на использование которых у вас есть разрешение. Результаты являются оценкой и могут быть ошибочны. Проверяйте источник и контекст перед важными решениями.',
            ),
            style: const TextStyle(color: _muted, fontSize: 11, height: 1.55),
          ),
        ),
      ],
    ),
  );

  Widget _eyebrow(String text) => Text(
    '▪  $text',
    style: const TextStyle(
      color: _bright,
      fontSize: 10,
      letterSpacing: 1,
      fontWeight: FontWeight.w700,
    ),
  );

  Widget _tag(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: const Color(0xFF1D3157),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: _bright,
        fontSize: 8,
        fontWeight: FontWeight.w700,
        letterSpacing: .5,
      ),
    ),
  );
}
