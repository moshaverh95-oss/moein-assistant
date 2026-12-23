import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// Persian offline voice for MOEIN. The model is bundled with the APK and
/// copied to app storage on first use, so speech works without network access.
class PersianTtsService {
  PersianTtsService._();
  static final PersianTtsService instance = PersianTtsService._();

  static const String _modelDirName = 'vits-piper-fa_IR-gyro-medium';
  static const String _assetPrefix = 'assets/tts/$_modelDirName/';
  static const String _modelFile = 'fa_IR-gyro-medium.onnx';
  static const String _tokensFile = 'tokens.txt';

  final AudioPlayer _player = AudioPlayer();
  final Map<int, Completer<void>> _pending = {};
  final Completer<void> _ready = Completer<void>();
  ReceivePort? _messages;
  Isolate? _isolate;
  SendPort? _commands;
  int _nextId = 0;
  bool _starting = false;

  Future<void> initialize() async {
    if (_commands != null) return;
    if (_starting) return _ready.future;
    _starting = true;
    try {
      final base = await _prepareModel();
      _messages = ReceivePort();
      _messages!.listen(_onMessage);
      _isolate = await Isolate.spawn<Map<String, Object>>(
        _workerEntry,
        <String, Object>{'reply': _messages!.sendPort, 'base': base},
        debugName: 'MOEIN Persian TTS',
        errorsAreFatal: true,
      );
      await _ready.future.timeout(const Duration(minutes: 3));
      if (_isolate == null) throw StateError('موتور گفتار فارسی راه‌اندازی نشد.');
      await _player.setVolume(1.0);
      await _player.setReleaseMode(ReleaseMode.stop);
    } catch (e) {
      _starting = false;
      if (!_ready.isCompleted) _ready.completeError(e);
      rethrow;
    }
  }

  Future<String> _prepareModel() async {
    final support = await getApplicationSupportDirectory();
    final root = Directory('${support.path}/tts');
    final base = Directory('${root.path}/$_modelDirName');
    final model = File('${base.path}/$_modelFile');
    final tokens = File('${base.path}/$_tokensFile');
    if (await model.exists() && await tokens.exists() &&
        await model.length() > 10000000) {
      return base.path;
    }

    await base.create(recursive: true);
    final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
    final assets = manifest.listAssets()
        .where((asset) => asset.startsWith(_assetPrefix))
        .toList();
    if (assets.isEmpty) {
      throw Exception('فایل صدای فارسی در بسته نصب برنامه پیدا نشد. نسخه کامل MOEIN را نصب کن.');
    }
    for (final asset in assets) {
      final relative = asset.substring('assets/tts/'.length);
      final destination = File('${root.path}/$relative');
      await destination.parent.create(recursive: true);
      final data = await rootBundle.load(asset);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      if (!await destination.exists() || await destination.length() != bytes.length) {
        await destination.writeAsBytes(bytes, flush: true);
      }
    }
    if (!await model.exists() || !await tokens.exists() || await model.length() < 10000000) {
      throw Exception('مدل صدای فارسی ناقص است. APK را دوباره و کامل نصب کن.');
    }
    final espeak = Directory('${base.path}/espeak-ng-data');
    if (!await espeak.exists()) {
      throw Exception('داده تلفظ فارسی (eSpeak) در بسته برنامه موجود نیست.');
    }
    return base.path;
  }

  void _onMessage(dynamic message) async {
    if (message is! Map) return;
    final type = message['type'];
    if (type == 'ready') {
      _commands = message['commands'] as SendPort;
      if (!_ready.isCompleted) _ready.complete();
      return;
    }
    if (type == 'init_error') {
      final error = Exception(message['message']?.toString() ?? 'راه‌اندازی موتور فارسی ناموفق بود.');
      if (!_ready.isCompleted) _ready.completeError(error);
      return;
    }
    final id = message['id'] as int?;
    if (id == null) return;
    final completer = _pending.remove(id);
    if (type == 'error') {
      completer?.completeError(Exception(message['message']?.toString() ?? 'تولید صدای فارسی ناموفق بود.'));
      return;
    }
    if (type == 'audio' && message['bytes'] is TransferableTypedData) {
      try {
        final bytes = (message['bytes'] as TransferableTypedData).materialize().asUint8List();
        if (bytes.length < 44) throw Exception('خروجی صوتی خالی یا نامعتبر است.');
        await _player.stop();
        await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
        completer?.complete();
      } catch (e) {
        completer?.completeError(e);
      }
    }
  }

  Future<void> speak(String text) async {
    final value = text.trim();
    if (value.isEmpty) throw ArgumentError('متن برای پخش خالی است.');
    await initialize();
    final id = _nextId++;
    final done = Completer<void>();
    _pending[id] = done;
    _commands!.send(<String, Object>{'type': 'speak', 'id': id, 'text': value});
    return done.future.timeout(const Duration(minutes: 2), onTimeout: () {
      _pending.remove(id);
      throw TimeoutException('تولید صدای فارسی بیش از حد طول کشید.');
    });
  }

  Future<void> stop() => _player.stop();

  static Future<void> _workerEntry(Map<String, Object> args) async {
    final reply = args['reply'] as SendPort;
    final base = args['base'] as String;
    final commands = ReceivePort();
    sherpa.OfflineTts? engine;
    try {
      // Load native sherpa-onnx bindings asynchronously inside the worker isolate.
      // This matches the package's current Dart examples and ensures the FFI
      // library is ready before constructing OfflineTts.
      await sherpa.initBindingsAsync();
      final model = sherpa.OfflineTtsModelConfig(
        vits: sherpa.OfflineTtsVitsModelConfig(
          model: '$base/$_modelFile',
          tokens: '$base/$_tokensFile',
          dataDir: '$base/espeak-ng-data',
          lexicon: '',
        ),
        numThreads: 1,
        // Keep native diagnostics enabled while validating on-device speech.
        debug: true,
      );
      engine = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
        model: model,
      ));
      reply.send(<String, Object>{
        'type': 'ready',
        'commands': commands.sendPort,
        'sampleRate': engine.sampleRate,
        'numSpeakers': engine.numSpeakers,
      });
    } catch (e) {
      reply.send(<String, Object>{'type': 'init_error', 'message': e.toString()});
      commands.close();
      return;
    }

    commands.listen((dynamic message) {
      if (message is! Map || message['type'] != 'speak') return;
      final id = message['id'] as int;
      final text = message['text'] as String;
      try {
        // Follow the official Persian Gyro example for sherpa-onnx 2.0.4.
        // Normalize Arabic/Persian variants and invisible formatting marks
        // before passing text to Piper's phonemizer.
        final normalizedText = text
            .replaceAll('ي', 'ی')
            .replaceAll('ك', 'ک')
            .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
            .replaceAll(RegExp(r'[\u200B-\u200F\uFEFF]'), '')
            .replaceAll(RegExp(r'\s+'), ' ')
            .trim();
        // Use Sherpa's simple Piper generation entry point. The advanced
        // GenerationConfig FFI path returned an empty GeneratedAudio on the
        // target Android device (sampleRate=0, samples=0), while the model
        // itself initialized correctly at 22050 Hz. The simple API passes
        // only sid/speed and avoids optional FFI struct fields.
        final generated = engine!.generate(
          text: normalizedText,
          sid: 0,
          speed: 1.0,
        );
        final hasNonZeroAudio = generated.samples.any((sample) => sample.abs() > 1e-7);
        if (generated.samples.isEmpty || !hasNonZeroAudio || generated.sampleRate <= 0) {
          throw Exception(
            'مدل فارسی صدای قابل پخش تولید نکرد. '
            '(تعداد نمونه: ${generated.samples.length}، '
            'نرخ نمونه‌برداری: ${generated.sampleRate}، '
            'نرخ مدل: ${engine.sampleRate}، '
            'تعداد گوینده: ${engine.numSpeakers}، '
            'نسخه Sherpa: ${sherpa.getVersion()}).',
          );
        }
        final wav = _encodeWav(generated.samples, generated.sampleRate);
        reply.send(<String, Object>{
          'type': 'audio',
          'id': id,
          'bytes': TransferableTypedData.fromList(<Uint8List>[wav]),
        });
      } catch (e) {
        reply.send(<String, Object>{'type': 'error', 'id': id, 'message': e.toString()});
      }
    });
  }

  static Uint8List _encodeWav(Float32List samples, int sampleRate) {
    final dataLength = samples.length * 2;
    final bytes = Uint8List(44 + dataLength);
    final data = ByteData.sublistView(bytes);
    void ascii(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        bytes[offset + i] = value.codeUnitAt(i);
      }
    }
    ascii(0, 'RIFF');
    data.setUint32(4, 36 + dataLength, Endian.little);
    ascii(8, 'WAVE');
    ascii(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, sampleRate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    ascii(36, 'data');
    data.setUint32(40, dataLength, Endian.little);
    for (var i = 0; i < samples.length; i++) {
      final sample = samples[i].clamp(-1.0, 1.0);
      final pcm = (sample < 0 ? sample * 32768 : sample * 32767).round();
      data.setInt16(44 + i * 2, pcm, Endian.little);
    }
    return bytes;
  }
}
