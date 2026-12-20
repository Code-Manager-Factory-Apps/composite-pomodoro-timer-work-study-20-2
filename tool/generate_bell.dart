import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

/// Synthesizes a loud, resonant multi-ring metallic desk bell PCM WAV
/// (6 distinct rings over ~9 seconds, normalized near -1 dBFS) and writes
/// identical copies to:
///   - assets/audio/loud_bell.wav
///   - android/app/src/main/res/raw/loud_bell.wav
void main() {
  const sampleRate = 44100;
  const durationSeconds = 9.0;
  final totalSamples = (sampleRate * durationSeconds).round();

  // Six distinct, evenly spaced desk-bell strikes over 9 seconds.
  const strikeTimes = <double>[0.05, 1.45, 2.85, 4.25, 5.65, 7.05];

  // Inharmonic metallic desk-bell partials: (freqHz, amplitude, decayRate/s).
  const partials = <(double, double, double)>[
    (1174.66, 1.00, 2.1), // Fundamental (D6)
    (1176.80, 0.55, 2.2), // Slight detune for metallic shimmer
    (2349.32, 0.65, 3.0), // Octave
    (3237.40, 0.45, 4.2), // Inharmonic bell mode
    (4569.40, 0.30, 5.8), // Upper metallic ring
    (6347.90, 0.18, 8.0), // Bright shimmer
  ];

  final mix = Float64List(totalSamples);

  for (var sIdx = 0; sIdx < strikeTimes.length; sIdx++) {
    final startSample = (strikeTimes[sIdx] * sampleRate).round();
    // Slight accent variation across strikes while keeping every ring loud.
    final strikeGain = sIdx.isEven ? 1.0 : 0.94;

    for (var i = startSample; i < totalSamples; i++) {
      final t = (i - startSample) / sampleRate;
      if (t > 2.4) break; // Tail is negligible after 2.4s.

      // Fast 2ms attack envelope to avoid clicks while preserving punch.
      final attack = t < 0.002 ? (t / 0.002) : 1.0;

      var sample = 0.0;
      for (final (freq, amp, decay) in partials) {
        sample += amp * math.sin(2.0 * math.pi * freq * t) * math.exp(-decay * t);
      }

      // Crisp metallic clapper transient in the first 10ms.
      if (t < 0.010) {
        final transientEnv = math.exp(-420.0 * t);
        final transient = math.sin(2.0 * math.pi * 4120.0 * t) +
            0.6 * math.sin(2.0 * math.pi * 6890.0 * t);
        sample += 0.45 * transient * transientEnv;
      }

      mix[i] += strikeGain * attack * sample;
    }
  }

  // Normalize peak to -1 dBFS (10^(-1/20) ~= 0.89125 of full 16-bit scale).
  var peak = 0.0;
  for (var i = 0; i < totalSamples; i++) {
    final absVal = mix[i].abs();
    if (absVal > peak) peak = absVal;
  }
  if (peak <= 0.0) {
    stderr.writeln('Error: synthesized waveform has zero amplitude.');
    exitCode = 1;
    return;
  }

  final targetPeak = math.pow(10.0, -1.0 / 20.0) * 32767.0;
  final scale = targetPeak / peak;

  final pcmBytes = ByteData(totalSamples * 2);
  for (var i = 0; i < totalSamples; i++) {
    final quantized = (mix[i] * scale).round().clamp(-32767, 32767);
    pcmBytes.setInt16(i * 2, quantized, Endian.little);
  }

  final wavBytes = _encodeWav16Mono(
    sampleRate: sampleRate,
    pcmData: pcmBytes.buffer.asUint8List(),
  );

  final appRoot = _resolveAppRoot();
  final outputPaths = <String>[
    '${appRoot.path}/assets/audio/loud_bell.wav',
    '${appRoot.path}/android/app/src/main/res/raw/loud_bell.wav',
  ];

  for (final path in outputPaths) {
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(wavBytes, flush: true);
    stdout.writeln('Wrote ${wavBytes.length} bytes to $path');
  }
}

Uint8List _encodeWav16Mono({
  required int sampleRate,
  required Uint8List pcmData,
}) {
  const channels = 1;
  const bitsPerSample = 16;
  final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
  const blockAlign = channels * (bitsPerSample ~/ 8);
  final dataSize = pcmData.length;
  final chunkSize = 36 + dataSize;

  final header = ByteData(44);
  // "RIFF"
  header.setUint8(0, 0x52);
  header.setUint8(1, 0x49);
  header.setUint8(2, 0x46);
  header.setUint8(3, 0x46);
  header.setUint32(4, chunkSize, Endian.little);
  // "WAVE"
  header.setUint8(8, 0x57);
  header.setUint8(9, 0x41);
  header.setUint8(10, 0x56);
  header.setUint8(11, 0x45);
  // "fmt "
  header.setUint8(12, 0x66);
  header.setUint8(13, 0x6D);
  header.setUint8(14, 0x74);
  header.setUint8(15, 0x20);
  header.setUint32(16, 16, Endian.little); // PCM subchunk size
  header.setUint16(20, 1, Endian.little); // AudioFormat = 1 (PCM)
  header.setUint16(22, channels, Endian.little);
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, byteRate, Endian.little);
  header.setUint16(32, blockAlign, Endian.little);
  header.setUint16(34, bitsPerSample, Endian.little);
  // "data"
  header.setUint8(36, 0x64);
  header.setUint8(37, 0x61);
  header.setUint8(38, 0x74);
  header.setUint8(39, 0x61);
  header.setUint32(40, dataSize, Endian.little);

  final out = BytesBuilder(copy: false)
    ..add(header.buffer.asUint8List())
    ..add(pcmData);
  return out.toBytes();
}

Directory _resolveAppRoot() {
  final cwd = Directory.current;
  if (File('${cwd.path}/pubspec.yaml').existsSync()) {
    return cwd;
  }
  final nested = Directory('${cwd.path}/app');
  if (File('${nested.path}/pubspec.yaml').existsSync()) {
    return nested;
  }
  return cwd;
}
