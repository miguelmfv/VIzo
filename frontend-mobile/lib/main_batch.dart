import 'dart:io';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'dart:math' as math;

import '/features/face_analysis/face_metrics_calculator.dart';

const _exts = {'.jpg', '.jpeg', '.png', '.webp', '.bmp'};
const _sep = ';';

// Havia aqui um `_saveFaceOval = true` que nada lia: o contorno do rosto
// (os 36 pontos) já entra pelo `_contourTypes['face']` e é sempre salvo.
// A constante era vestigial e o analyzer a apontava como código morto.

/// Landmarks: mesmos nomes do JSON do app.
const _landmarkTypes = <String, FaceLandmarkType>{
  'bottomMouth': FaceLandmarkType.bottomMouth,
  'rightMouth': FaceLandmarkType.rightMouth,
  'leftMouth': FaceLandmarkType.leftMouth,
  'rightEye': FaceLandmarkType.rightEye,
  'leftEye': FaceLandmarkType.leftEye,
  'rightEar': FaceLandmarkType.rightEar,
  'leftEar': FaceLandmarkType.leftEar,
  'rightCheek': FaceLandmarkType.rightCheek,
  'leftCheek': FaceLandmarkType.leftCheek,
  'noseBase': FaceLandmarkType.noseBase,
};

/// Contornos: mesmos nomes do JSON do app.
const _contourTypes = <String, FaceContourType>{
  'face': FaceContourType.face,
  'leftEyebrowTop': FaceContourType.leftEyebrowTop,
  'leftEyebrowBottom': FaceContourType.leftEyebrowBottom,
  'rightEyebrowTop': FaceContourType.rightEyebrowTop,
  'rightEyebrowBottom': FaceContourType.rightEyebrowBottom,
  'leftEye': FaceContourType.leftEye,
  'rightEye': FaceContourType.rightEye,
  'upperLipTop': FaceContourType.upperLipTop,
  'upperLipBottom': FaceContourType.upperLipBottom,
  'lowerLipTop': FaceContourType.lowerLipTop,
  'lowerLipBottom': FaceContourType.lowerLipBottom,
  'noseBridge': FaceContourType.noseBridge,
  'noseBottom': FaceContourType.noseBottom,
  'leftCheek': FaceContourType.leftCheek,
  'rightCheek': FaceContourType.rightCheek,
};

/// Nº de pontos de cada contorno (conferido com o JSON do app).
const _contourSizes = <String, int>{
  'face': 36,
  'leftEyebrowTop': 5,
  'leftEyebrowBottom': 5,
  'rightEyebrowTop': 5,
  'rightEyebrowBottom': 5,
  'leftEye': 16,
  'rightEye': 16,
  'upperLipTop': 11,
  'upperLipBottom': 9,
  'lowerLipTop': 9,
  'lowerLipBottom': 9,
  'noseBridge': 2,
  'noseBottom': 3,
  'leftCheek': 1,
  'rightCheek': 1,
};


/// Cabeçalho fixo: a ordem não depende da primeira imagem processada.
final List<String> _header = [
  'relative_path', 'file_name', 'frame_id', 'source_type',
  // ratios (iguais ao JSON do app)
  'height_to_width_ratio', 'forehead_to_face_width_ratio',
  'jaw_to_face_width_ratio', 'face_width_to_eye_distance_ratio',
  // depuração (px)
  'face_width_px', 'face_height_px', 'eye_distance_px',
  // pose
  'pose_yaw', 'pose_pitch', 'pose_roll',
  // expression
  'smiling_probability', 'left_eye_open_probability',
  'right_eye_open_probability',
  // bounding box
  'bbox_left', 'bbox_top', 'bbox_width', 'bbox_height',
  // landmarks
  for (final n in _landmarkTypes.keys) ...['lm_${n}_x', 'lm_${n}_y'],
  // contours
  for (final e in _contourSizes.entries)
    for (var k = 0; k < e.value; k++) ...['ct_${e.key}_x$k', 'ct_${e.key}_y$k'],
];


/// Ponto de integração com o seu código existente.
/// Deve devolver as MESMAS métricas que o app já extrai (chave -> valor),
/// ou null se não for possível calcular (ex.: contornos ausentes).
Map<String, Object?>? extractMetrics(Face face) {
  final oval = face.contours[FaceContourType.face]?.points;
  final leftEye = _eyeCenter(face, FaceLandmarkType.leftEye, FaceContourType.leftEye);
  final rightEye = _eyeCenter(face, FaceLandmarkType.rightEye, FaceContourType.rightEye);
  if (oval == null || leftEye == null || rightEye == null) return null;

  final m = FaceMetricsCalculator.calculate(
    faceOval: oval,
    leftEye: leftEye,
    rightEye: rightEye,
  );
  if (m == null) return null;

  return {
    ...m.toJson(), // as 4 razões, com os mesmos nomes do contrato com a API
    // colunas de depuração (não vão ao backend)
    'face_width_px': m.faceWidthPx,
    'face_height_px': m.faceHeightPx,
    'eye_distance_px': m.eyeDistancePx,
  };
}

math.Point<int>? _eyeCenter(Face face, FaceLandmarkType lm, FaceContourType c) {
  final pos = face.landmarks[lm]?.position;
  if (pos != null) return pos;
  final pts = face.contours[c]?.points;
  if (pts == null || pts.isEmpty) return null;
  final x = pts.map((p) => p.x).reduce((a, b) => a + b) / pts.length;
  final y = pts.map((p) => p.y).reduce((a, b) => a + b) / pts.length;
  return math.Point(x.round(), y.round());
}

void main() => runApp(const MaterialApp(home: BatchPage()));

class BatchPage extends StatefulWidget {
  const BatchPage({super.key});
  @override
  State<BatchPage> createState() => _BatchPageState();
}

class _BatchPageState extends State<BatchPage> {
  String _status = 'Pronto.';
  bool _running = false;

  Future<void> _start() async {
    setState(() => _running = true);
    final ext = await getExternalStorageDirectory();
    final root = Directory(p.join(ext!.path, 'dataset'));
    final out = Directory(p.join(ext.path, 'output'));
    if (!await root.exists()) {
      setState(() {
        _status = 'Dataset não encontrado em:\n${root.path}';
        _running = false;
      });
      return;
    }
    await runBatch(root, out, (m) => setState(() => _status = m));
    setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Extração em lote')),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(children: [
        ElevatedButton(
          onPressed: _running ? null : _start,
          child: const Text('Iniciar'),
        ),
        const SizedBox(height: 16),
        Text(_status),
      ]),
    ),
  );
}

String _csv(Object? v) {
  if (v == null) return '';
  final s = v.toString();
  return (s.contains(_sep) || s.contains('"') || s.contains('\n'))
      ? '"${s.replaceAll('"', '""')}"'
      : s;
}

Future<void> runBatch(
    Directory root, Directory out, void Function(String) log) async {
  await out.create(recursive: true);
  final csvFile = File(p.join(out.path, 'faces.csv'));
  final skipFile = File(p.join(out.path, 'skipped.txt'));

  // --- retomada: o que já foi processado ---
  final done = <String>{};
  final hasCsv = await csvFile.exists() && await csvFile.length() > 0;
  if (hasCsv) {
    final lines = await csvFile.readAsLines();
    for (final l in lines.skip(1)) {
      done.add(l.split(_sep).first);
    }
  }
  if (await skipFile.exists()) {
    for (final l in await skipFile.readAsLines()) {
      done.add(l.split('\t').first);
    }
  }

  // Mesmas opções do analisador do app.
  final detector = FaceDetector(
    options: FaceDetectorOptions(
      performanceMode: FaceDetectorMode.accurate,
      enableContours: true,
      enableLandmarks: true,
      enableClassification: true,
      minFaceSize: 0.25,
      enableTracking: true,
    ),
  );

  final files = await root
      .list(recursive: true)
      .where((e) => e is File && _exts.contains(p.extension(e.path).toLowerCase()))
      .cast<File>()
      .toList();
  files.sort((a, b) => a.path.compareTo(b.path));

  final csvSink = csvFile.openWrite(mode: FileMode.append);
  final skipSink = skipFile.openWrite(mode: FileMode.append);
  if (!hasCsv) csvSink.writeln(_header.join(_sep));
  int ok = 0, skipped = 0, i = 0;

  try {
    for (final f in files) {
      i++;
      final rel = p.relative(f.path, from: root.path).replaceAll('\\', '/');
      if (done.contains(rel)) continue;

      try {
        final faces = await detector
            .processImage(InputImage.fromFilePath(f.path))
            .timeout(const Duration(seconds: 30));
        if (faces.isEmpty) {
          skipSink.writeln('$rel\tsem_rosto');
          skipped++;
          continue;
        }
        final face = faces.first;
        final metrics = extractMetrics(face);
        if (metrics == null) {
          skipSink.writeln('$rel\tmetricas_indisponiveis');
          skipped++;
          continue;
        }

        final parts = rel.split('/');
        final row = <String, Object?>{
          'relative_path': rel,
          'file_name': p.basename(f.path), // nome.extensão
          'frame_id': parts.first,
          'source_type': parts.length >= 3 ? parts[1] : '',
          ...metrics, // 4 ratios + face_width_px, face_height_px, eye_distance_px
          'pose_yaw': face.headEulerAngleY,
          'pose_pitch': face.headEulerAngleX,
          'pose_roll': face.headEulerAngleZ,
          'smiling_probability': face.smilingProbability,
          'left_eye_open_probability': face.leftEyeOpenProbability,
          'right_eye_open_probability': face.rightEyeOpenProbability,
          'bbox_left': face.boundingBox.left,
          'bbox_top': face.boundingBox.top,
          'bbox_width': face.boundingBox.width,
          'bbox_height': face.boundingBox.height,
        };

        for (final e in _landmarkTypes.entries) {
          final pos = face.landmarks[e.value]?.position;
          row['lm_${e.key}_x'] = pos?.x;
          row['lm_${e.key}_y'] = pos?.y;
        }

        for (final e in _contourTypes.entries) {
          final pts = face.contours[e.value]?.points ?? const [];
          final n = _contourSizes[e.key]!;
          for (var k = 0; k < pts.length && k < n; k++) {
            row['ct_${e.key}_x$k'] = pts[k].x;
            row['ct_${e.key}_y$k'] = pts[k].y;
          }
        }

        csvSink.writeln(_header.map((h) => _csv(row[h])).join(_sep));
        ok++;
      } catch (e) {
        skipSink.writeln('$rel\terro: $e');
        skipped++;
      }

      if (i % 25 == 0) {
        await csvSink.flush();
        await skipSink.flush();
        log('$i / ${files.length}  |  salvos: $ok  |  ignorados: $skipped');
      }
    }
  } finally {
    await csvSink.close();
    await skipSink.close();
    await detector.close();
  }
  log('Concluído. Salvos: $ok | Ignorados: $skipped\nSaída: ${out.path}');
}