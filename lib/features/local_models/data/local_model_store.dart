import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pocketstrike/core/services/notification_service.dart';
import 'package:pocketstrike/core/storage/prefs_provider.dart';
import 'package:pocketstrike/features/local_models/data/local_model_engine.dart';
import 'package:pocketstrike/features/local_models/data/local_model_info.dart';
import 'package:uuid/uuid.dart';

class LocalModelState {
  const LocalModelState({
    this.models = const [],
    this.activeModelId,
    this.isLoadingModel = false,
    this.loadingModelId,
    this.downloadProgress = const {},
    this.downloadingModelId,
    this.downloadStatus = const {},
    this.totalDeviceRamGb = 8.0,
    this.errorMessage,
  });

  final List<LocalModelInfo> models;
  final String? activeModelId;
  final bool isLoadingModel;
  final String? loadingModelId;
  final Map<String, double> downloadProgress;
  final String? downloadingModelId;
  final Map<String, String> downloadStatus;
  final double totalDeviceRamGb;
  final String? errorMessage;

  bool isDownloading(String modelId) => downloadingModelId == modelId;
  double getProgress(String modelId) => downloadProgress[modelId] ?? 0.0;
  String? getStatus(String modelId) => downloadStatus[modelId];

  LocalModelInfo? get activeModel {
    if (activeModelId == null) {
      return models.where((m) => m.isLoadedInRam).firstOrNull ??
          models.where((m) => m.isDownloaded).firstOrNull ??
          models.firstOrNull;
    }
    return models.where((m) => m.id == activeModelId).firstOrNull;
  }

  double get totalAllocatedRamMb {
    var total = 0.0;
    for (final m in models) {
      if (m.isLoadedInRam) total += m.ramUsageMb;
    }
    return total;
  }

  LocalModelState copyWith({
    List<LocalModelInfo>? models,
    String? activeModelId,
    bool? isLoadingModel,
    String? loadingModelId,
    Map<String, double>? downloadProgress,
    String? downloadingModelId,
    Map<String, String>? downloadStatus,
    double? totalDeviceRamGb,
    String? errorMessage,
    bool clearActiveModel = false,
    bool clearLoadingModelId = false,
    bool clearDownloadingId = false,
    bool clearError = false,
  }) =>
      LocalModelState(
        models: models ?? this.models,
        activeModelId: clearActiveModel
            ? null
            : (activeModelId ?? this.activeModelId),
        isLoadingModel: isLoadingModel ?? this.isLoadingModel,
        loadingModelId: clearLoadingModelId
            ? null
            : (loadingModelId ?? this.loadingModelId),
        downloadProgress: downloadProgress ?? this.downloadProgress,
        downloadingModelId: clearDownloadingId
            ? null
            : (downloadingModelId ?? this.downloadingModelId),
        downloadStatus: downloadStatus ?? this.downloadStatus,
        totalDeviceRamGb: totalDeviceRamGb ?? this.totalDeviceRamGb,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      );
}

final localModelStoreProvider =
    NotifierProvider<LocalModelStoreNotifier, LocalModelState>(
        LocalModelStoreNotifier.new);

class LocalModelStoreNotifier extends Notifier<LocalModelState> {
  static const _kLocalModelsKey = 'pocketstrike_local_models_json';
  static const _kActiveLocalModelIdKey = 'pocketstrike_active_local_model_id';
  static const _uuid = Uuid();
  final Map<String, CancelToken> _cancelTokens = {};

  static List<LocalModelInfo> get defaultPresetModels => [
        LocalModelInfo(
          id: 'preset_qwen25_05b',
          name: 'Copper 0.5B',
          filePath: '/storage/emulated/0/Download/copper-0.5b.gguf',
          downloadUrl: 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf',
          fileSizeBytes: 491400032, // ~468 MB
          type: LocalModelType.chatGguf,
          quantization: 'Q4_K_M',
          isLoadedInRam: false,
          ramUsageMb: 450,
          contextSize: 2048,
          threads: 4,
          gpuLayers: 0,
          description: 'Compact 0.5B on-device model built for fast private reasoning.',
          isDefault: true,
          importedAt: DateTime.now(),
        ),
      ];

  @override
  LocalModelState build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    final rawJson = prefs.getString(_kLocalModelsKey);
    final activeId = prefs.getString(_kActiveLocalModelIdKey);

    List<LocalModelInfo> models = [];
    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final list = jsonDecode(rawJson) as List;
        models = list
            .map((item) => LocalModelInfo.fromJson(item as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    // Keep only active library preset (Copper 0.5B) + user-imported models
    final presetMap = {for (final p in defaultPresetModels) p.id: p};
    final prevCount = models.length;
    models = models
        .where((m) => !m.id.startsWith('preset_') || presetMap.containsKey(m.id))
        .map((m) {
      if (presetMap.containsKey(m.id)) {
        final preset = presetMap[m.id]!;
        final keepExistingPath = m.filePath.isNotEmpty &&
            LocalModelInfo.isValidGgufFile(
              m.filePath,
              expectedBytes: preset.fileSizeBytes,
            );
        return m.copyWith(
          name: preset.name,
          filePath: keepExistingPath ? m.filePath : preset.filePath,
          downloadUrl: preset.downloadUrl,
          fileSizeBytes: preset.fileSizeBytes,
          quantization: preset.quantization,
          description: preset.description,
          type: preset.type,
          isLoadedInRam: LocalLlamaNativeService.instance.loadedModelPath ==
              (keepExistingPath ? m.filePath : preset.filePath),
        );
      }
      return m;
    }).toList();

    // Merge missing default presets
    final existingIds = models.map((m) => m.id).toSet();
    final missingPresets = defaultPresetModels
        .where((preset) => !existingIds.contains(preset.id))
        .toList();

    if (missingPresets.isNotEmpty || models.isEmpty || models.length != prevCount) {
      models = [...missingPresets, ...models];
      _saveModels(models);
    }

    final resolvedActiveId = (activeId != null && models.any((m) => m.id == activeId))
        ? activeId
        : null;

    return LocalModelState(
      models: models,
      activeModelId: resolvedActiveId ??
          models.where((m) => m.isLoadedInRam).firstOrNull?.id ??
          models.where((m) => m.isDownloaded).firstOrNull?.id ??
          models.firstOrNull?.id,
      totalDeviceRamGb: 8.0,
    );
  }

  Future<void> _saveModels(List<LocalModelInfo> models) async {
    final prefs = ref.read(sharedPreferencesProvider);
    final rawJson = jsonEncode(models.map((m) => m.toJson()).toList());
    await prefs.setString(_kLocalModelsKey, rawJson);
  }

  /// Imports a local GGUF / image model file from storage.
  Future<LocalModelInfo?> importModelFromFile() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.any,
      );

      if (files.isEmpty) return null;
      final file = files.first;
      var path = file.path;
      if (path == null) return null;

      final name = file.name;
      if (!LocalModelInfo.isValidGgufFile(path)) {
        state = state.copyWith(
          errorMessage:
              '"$name" is not a valid GGUF model (missing GGUF header or file is incomplete).',
        );
        return null;
      }

      // Copy out of volatile OS file_picker cache so Android never purges it
      if (path.contains('/cache/')) {
        final docDir = await getApplicationDocumentsDirectory();
        final modelsDir = Directory('${docDir.path}/models');
        if (!modelsDir.existsSync()) modelsDir.createSync(recursive: true);
        final persistentPath = '${modelsDir.path}/$name';
        await File(path).copy(persistentPath);
        path = persistentPath;
      }

      int size = 0;
      try {
        size = File(path).lengthSync();
      } catch (_) {}

      const type = LocalModelType.chatGguf;

      var quant = 'Q4_K_M';
      final nameUpper = name.toUpperCase();
      if (nameUpper.contains('Q4_K_M')) {
        quant = 'Q4_K_M';
      } else if (nameUpper.contains('Q4_0')) {
        quant = 'Q4_0';
      } else if (nameUpper.contains('Q5_K_M')) {
        quant = 'Q5_K_M';
      } else if (nameUpper.contains('Q8_0')) {
        quant = 'Q8_0';
      } else if (nameUpper.contains('FP16') || nameUpper.contains('F16')) {
        quant = 'FP16';
      } else if (nameUpper.contains('Q2_K')) {
        quant = 'Q2_K';
      }

      final model = LocalModelInfo(
        id: _uuid.v4(),
        name: name,
        filePath: path,
        fileSizeBytes: size,
        type: type,
        quantization: quant,
        isLoadedInRam: false,
        ramUsageMb: (size / (1024 * 1024) * 1.15),
        contextSize: 2048,
        threads: 4,
        gpuLayers: 16,
        isDefault: state.models.isEmpty,
        importedAt: DateTime.now(),
      );

      final updated = [...state.models, model];
      state = state.copyWith(models: updated);
      await _saveModels(updated);
      return model;
    } catch (e) {
      state = state.copyWith(errorMessage: 'Failed to import model: $e');
      return null;
    }
  }

  /// Downloads a GGUF model directly from HuggingFace to storage.
  Future<void> downloadModel(LocalModelInfo model) async {
    final url = model.downloadUrl;
    if (url == null || url.isEmpty) {
      state = state.copyWith(
        errorMessage: 'No direct download URL available for "${model.name}".',
      );
      return;
    }

    if (state.downloadingModelId == model.id) return;

    final cancelToken = CancelToken();
    _cancelTokens[model.id] = cancelToken;

    state = state.copyWith(
      downloadingModelId: model.id,
      downloadProgress: {...state.downloadProgress, model.id: 0.01},
      downloadStatus: {...state.downloadStatus, model.id: 'Connecting…'},
      clearError: true,
    );

    final notifService = ref.read(notificationServiceProvider);
    final notifId = model.name.hashCode.abs() % 100000;

    // Target storage directory (Android Downloads or App documents)
    final rawFileName = model.filePath.split('/').last.trim();
    final fileName = rawFileName.isNotEmpty ? rawFileName : model.name;
    String targetPath = '/storage/emulated/0/Download/$fileName';
    bool canWriteExternal = false;
    try {
      final downloadDir = Directory('/storage/emulated/0/Download');
      if (!downloadDir.existsSync()) {
        downloadDir.createSync(recursive: true);
      }
      final probe = File(
          '/storage/emulated/0/Download/.probe_${DateTime.now().millisecondsSinceEpoch}');
      probe.writeAsStringSync('test');
      probe.deleteSync();
      canWriteExternal = true;
    } catch (_) {
      canWriteExternal = false;
    }

    if (!canWriteExternal) {
      final docDir = await getApplicationDocumentsDirectory();
      targetPath = '${docDir.path}/$fileName';
    }

    final tempPath = '$targetPath.part';

    try {
      final dio = Dio(
        BaseOptions(
          followRedirects: true,
          maxRedirects: 10,
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(minutes: 60),
          headers: {
            'User-Agent':
                'Mozilla/5.0 (Linux; Android 15; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Mobile Safari/537.36',
            'Accept': '*/*',
          },
        ),
      );
      final tempFile = File(tempPath);
      int existingBytes = 0;
      if (tempFile.existsSync()) {
        final len = tempFile.lengthSync();
        if (len >= 4 && LocalModelInfo.hasGgufMagic(tempFile)) {
          existingBytes = len;
        } else {
          tempFile.deleteSync();
        }
      }

      final expectedPresetSize =
          model.id.startsWith('preset_') ? model.fileSizeBytes : 0;
      int lastNotifUpdate = 0;

      if (expectedPresetSize <= 0 || existingBytes < expectedPresetSize) {
        final response = await dio.get<ResponseBody>(
          url,
          cancelToken: cancelToken,
          options: Options(
            responseType: ResponseType.stream,
            headers: {
              'Accept-Encoding': 'identity',
              if (existingBytes > 0) 'Range': 'bytes=$existingBytes-',
            },
            validateStatus: (s) => s != null && (s == 200 || s == 206),
          ),
        );

        final isResume = response.statusCode == 206 && existingBytes > 0;
        if (!isResume) {
          existingBytes = 0;
        }

        final contentLen =
            int.tryParse(response.headers.value('content-length') ?? '') ?? 0;
        final totalBytes = isResume
            ? (existingBytes + contentLen)
            : (contentLen > 0 ? contentLen : model.fileSizeBytes);

        final sink = tempFile.openWrite(
          mode: isResume ? FileMode.append : FileMode.write,
        );
        int received = existingBytes;
        try {
          await for (final chunk in response.data!.stream) {
            if (cancelToken.isCancelled) break;
            sink.add(chunk);
            received += chunk.length;

            final denom = totalBytes > 0 ? totalBytes : 150 * 1024 * 1024;
            final progress = (received / denom).clamp(0.0, 1.0);
            final recMb = (received / (1024 * 1024)).toStringAsFixed(1);
            final totMb = (denom / (1024 * 1024)).toStringAsFixed(1);
            final statusStr =
                '${(progress * 100).toStringAsFixed(0)}% • $recMb MB / $totMb MB';

            final now = DateTime.now().millisecondsSinceEpoch;
            if (now - lastNotifUpdate > 400 || progress >= 0.99) {
              lastNotifUpdate = now;
              state = state.copyWith(
                downloadProgress: {...state.downloadProgress, model.id: progress},
                downloadStatus: {...state.downloadStatus, model.id: statusStr},
              );
              notifService.showDownloadProgress(
                id: notifId,
                title: 'Oracle: Downloading ${model.name}',
                body: statusStr,
                progress: (progress * 100).toInt(),
                maxProgress: 100,
                ongoing: true,
              );
            }
          }
          await sink.flush();
        } finally {
          await sink.close();
        }

        if (cancelToken.isCancelled) {
          if (tempFile.existsSync()) tempFile.deleteSync();
          state = state.copyWith(
            clearDownloadingId: true,
            downloadStatus: {...state.downloadStatus, model.id: 'Cancelled'},
          );
          await notifService.cancelNotification(notifId);
          return;
        }

        if (totalBytes > 0 && received != totalBytes) {
          throw StateError(
            'Incomplete download ($received / $totalBytes bytes). Tap Download to resume.',
          );
        }
      }

      if (!LocalModelInfo.isValidGgufFile(
        tempPath,
        expectedBytes: expectedPresetSize,
      )) {
        if (tempFile.existsSync()) tempFile.deleteSync();
        throw StateError(
          'Downloaded file failed GGUF integrity check (corrupt or truncated).',
        );
      }

      // Finalize verified file atomically
      final finalFile = File(targetPath);
      if (finalFile.existsSync()) finalFile.deleteSync();
      tempFile.renameSync(targetPath);

      // Success notification
      await notifService.showNotification(
        id: notifId,
        title: '✅ Model Download Complete',
        body: '${model.name} saved to Downloads folder! Tap to load into RAM.',
      );

      int fileSize = model.fileSizeBytes;
      try {
        final f = File(targetPath);
        if (f.existsSync()) fileSize = f.lengthSync();
      } catch (_) {}

      final updated = state.models.map((m) {
        if (m.id == model.id) {
          return m.copyWith(
            filePath: targetPath,
            fileSizeBytes: fileSize > 0 ? fileSize : m.fileSizeBytes,
          );
        }
        return m;
      }).toList();

      state = state.copyWith(
        models: updated,
        clearDownloadingId: true,
        downloadProgress: {...state.downloadProgress, model.id: 1.0},
        downloadStatus: {...state.downloadStatus, model.id: 'Downloaded'},
      );

      await _saveModels(updated);
    } catch (e) {
      if (cancelToken.isCancelled) {
        try {
          final tempFile = File(tempPath);
          if (tempFile.existsSync()) tempFile.deleteSync();
        } catch (_) {}
        state = state.copyWith(
          clearDownloadingId: true,
          downloadStatus: {...state.downloadStatus, model.id: 'Cancelled'},
        );
      } else {
        // Keep .part only when it has a valid GGUF header so retry can resume
        try {
          final tempFile = File(tempPath);
          if (tempFile.existsSync() && !LocalModelInfo.hasGgufMagic(tempFile)) {
            tempFile.deleteSync();
          }
        } catch (_) {}
        state = state.copyWith(
          clearDownloadingId: true,
          errorMessage: 'Download failed: $e',
          downloadStatus: {...state.downloadStatus, model.id: 'Failed'},
        );
      }
      await notifService.cancelNotification(notifId);
    } finally {
      _cancelTokens.remove(model.id);
    }
  }

  /// Cancels an in-progress model download.
  void cancelDownload(String modelId) {
    final token = _cancelTokens[modelId];
    if (token != null && !token.isCancelled) {
      token.cancel();
    }
  }

  /// Loads the selected model into RAM memory.
  Future<void> loadModelIntoRam(String modelId) async {
    state = state.copyWith(
      isLoadingModel: true,
      loadingModelId: modelId,
      clearError: true,
    );

    final targetModel = state.models.where((m) => m.id == modelId).firstOrNull;
    if (targetModel == null) {
      state = state.copyWith(
        isLoadingModel: false,
        clearLoadingModelId: true,
        errorMessage: 'Model configuration not found.',
      );
      return;
    }

    try {
      final effectivePath = targetModel.effectiveFilePath;
      final file = File(effectivePath);
      if (!file.existsSync()) {
        state = state.copyWith(
          isLoadingModel: false,
          clearLoadingModelId: true,
          errorMessage:
              'GGUF file not found at "$effectivePath". Please download or import the model first.',
        );
        return;
      }

      final expectedBytes =
          targetModel.id.startsWith('preset_') ? targetModel.fileSizeBytes : 0;
      if (!LocalModelInfo.isValidGgufFile(
        effectivePath,
        expectedBytes: expectedBytes,
      )) {
        if (targetModel.id.startsWith('preset_') && file.existsSync()) {
          try {
            file.deleteSync();
          } catch (_) {}
        }
        state = state.copyWith(
          models: [...state.models],
          isLoadingModel: false,
          clearLoadingModelId: true,
          errorMessage:
              'Model file is incomplete or corrupted (failed GGUF integrity check). Please tap Download to get a clean file.',
        );
        return;
      }

      final success = await LocalLlamaNativeService.instance.loadModel(
        targetModel.copyWith(filePath: effectivePath),
      );
      if (!success) {
        state = state.copyWith(
          isLoadingModel: false,
          clearLoadingModelId: true,
          errorMessage:
              'Failed to initialize GGUF model weights into RAM. Ensure file is a valid .gguf format.',
        );
        return;
      }

      final updated = state.models.map((m) {
        if (m.id == modelId) {
          var realSize = m.fileSizeBytes;
          try {
            final f = File(effectivePath);
            if (f.existsSync()) realSize = f.lengthSync();
          } catch (_) {}
          final ramUsage = realSize > 0 ? (realSize / (1024 * 1024) * 1.15) : m.ramUsageMb;
          return m.copyWith(
            filePath: effectivePath,
            isLoadedInRam: true,
            ramUsageMb: ramUsage > 0 ? ramUsage : m.ramUsageMb,
            fileSizeBytes: realSize > 0 ? realSize : m.fileSizeBytes,
          );
        }
        return m;
      }).toList();

      final prefs = ref.read(sharedPreferencesProvider);
      await prefs.setString(_kActiveLocalModelIdKey, modelId);

      state = state.copyWith(
        models: updated,
        activeModelId: modelId,
        isLoadingModel: false,
        clearLoadingModelId: true,
      );
      await _saveModels(updated);
    } catch (e) {
      state = state.copyWith(
        isLoadingModel: false,
        clearLoadingModelId: true,
        errorMessage: 'Error loading model into RAM: $e',
      );
    }
  }

  /// Unloads the model from RAM memory.
  Future<void> unloadModelFromRam(String modelId) async {
    try {
      await LocalLlamaNativeService.instance.unload();
    } catch (_) {}

    final updated = state.models.map((m) {
      if (m.id == modelId) {
        return m.copyWith(isLoadedInRam: false);
      }
      return m;
    }).toList();

    state = state.copyWith(models: updated);
    await _saveModels(updated);
  }

  /// Deletes an imported model from the list.
  Future<void> deleteModel(String modelId) async {
    if (state.activeModelId == modelId) {
      try {
        await LocalLlamaNativeService.instance.unload();
      } catch (_) {}
    }

    final updated = state.models.where((m) => m.id != modelId).toList();
    final newActiveId = state.activeModelId == modelId
        ? (updated.firstOrNull?.id)
        : state.activeModelId;

    state = state.copyWith(
      models: updated,
      activeModelId: newActiveId,
      clearActiveModel: newActiveId == null,
    );
    await _saveModels(updated);
  }

  /// Updates parameters for a model (Context size, CPU threads, GPU layers).
  Future<void> updateModelConfig(
    String modelId, {
    int? contextSize,
    int? threads,
    int? gpuLayers,
  }) async {
    final updated = state.models.map((m) {
      if (m.id == modelId) {
        return m.copyWith(
          contextSize: contextSize ?? m.contextSize,
          threads: threads ?? m.threads,
          gpuLayers: gpuLayers ?? m.gpuLayers,
        );
      }
      return m;
    }).toList();

    state = state.copyWith(models: updated);
    await _saveModels(updated);
  }

  /// Sets model type (Chat LLM vs Local Image Model).
  Future<void> setModelType(String modelId, LocalModelType type) async {
    final updated = state.models.map((m) {
      if (m.id == modelId) {
        return m.copyWith(type: type);
      }
      return m;
    }).toList();

    state = state.copyWith(models: updated);
    await _saveModels(updated);
  }

  void setActiveModel(String modelId) {
    state = state.copyWith(activeModelId: modelId);
    final prefs = ref.read(sharedPreferencesProvider);
    prefs.setString(_kActiveLocalModelIdKey, modelId);
  }
}
