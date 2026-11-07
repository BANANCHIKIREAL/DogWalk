import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

class StreetTiles {
  StreetTiles(this.directory);
  final String? directory;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
  final _loading = <(int, int, int), Future<Uint8List?>>{};

  Future<Uint8List?> get(int z, int x, int y) => _loading.putIfAbsent(
    (z, x, y),
    () => _load(z, x, y).whenComplete(() {
      _loading.remove((z, x, y));
    }),
  );

  Future<Uint8List?> _load(int z, int x, int y) async {
    final prefix = directory == null ? null : '$directory/$z-$x-$y';
    Uint8List? cached;
    Map<String, dynamic> metadata = {};
    if (prefix != null) {
      try {
        cached = await File('$prefix.png').readAsBytes();
        final decoded = jsonDecode(await File('$prefix.json').readAsString());
        if (decoded is Map<String, dynamic>) metadata = decoded;
        final expiration = metadata['until'];
        if (expiration is int &&
            expiration > DateTime.now().millisecondsSinceEpoch) {
          return cached;
        }
      } on FileSystemException {
        // Android can reclaim cache files at any time.
      } on FormatException {
        metadata = {};
      }
    }

    try {
      final request = await _client.getUrl(
        Uri.https('tile.openstreetmap.org', '/$z/$x/$y.png'),
      );
      request.followRedirects = false;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'DogWalk/0.5 (https://github.com/BANANCHIKIREAL)',
      );
      if (cached != null) {
        final tag = metadata['etag'], modified = metadata['modified'];
        if (tag is String) {
          request.headers.set(HttpHeaders.ifNoneMatchHeader, tag);
        }
        if (modified is String) {
          request.headers.set(HttpHeaders.ifModifiedSinceHeader, modified);
        }
      }
      final response = await request.close().timeout(
        const Duration(seconds: 12),
      );
      final headers = response.headers;
      final control = headers.value(HttpHeaders.cacheControlHeader) ?? '';
      Uint8List? bytes;
      if (response.statusCode == HttpStatus.notModified) {
        await response.drain<void>().timeout(const Duration(seconds: 10));
        bytes = cached;
      } else if (response.statusCode == HttpStatus.ok &&
          headers.contentType?.mimeType == 'image/png') {
        final buffer = BytesBuilder(copy: false);
        await for (final chunk in response.timeout(
          const Duration(seconds: 10),
        )) {
          buffer.add(chunk);
          if (buffer.length > 1024 * 1024) return cached;
        }
        bytes = buffer.takeBytes();
      } else {
        await response.drain<void>().timeout(const Duration(seconds: 10));
        debugPrint('DogWalk street tiles HTTP ${response.statusCode}');
        return cached;
      }

      if (prefix != null && bytes != null && !control.contains('no-store')) {
        try {
          await Directory(directory!).create(recursive: true);
          if (response.statusCode != HttpStatus.notModified) {
            final tile = await File('$prefix.png.tmp').writeAsBytes(bytes);
            await tile.rename('$prefix.png');
          }
          final header = await File('$prefix.json.tmp').writeAsString(
            jsonEncode({
              'until': _expiration(headers, control).millisecondsSinceEpoch,
              'etag': headers.value(HttpHeaders.etagHeader) ?? metadata['etag'],
              'modified':
                  headers.value(HttpHeaders.lastModifiedHeader) ??
                  metadata['modified'],
            }),
          );
          await header.rename('$prefix.json');
        } on FileSystemException {
          // Display the received tile even if the cache is unavailable.
        }
      }
      return bytes;
    } on Exception catch (error) {
      debugPrint('DogWalk street tiles unavailable (${error.runtimeType})');
      return cached;
    }
  }

  DateTime _expiration(HttpHeaders headers, String control) {
    final now = DateTime.now();
    if (control.contains('no-cache')) return now;
    final age = int.tryParse(headers.value('age') ?? '') ?? 0;
    final maxAge = int.tryParse(
      RegExp(r'(?:^|,\s*)max-age=(\d+)').firstMatch(control)?.group(1) ?? '',
    );
    if (maxAge != null) return now.add(Duration(seconds: maxAge - age));
    final expires = headers.value(HttpHeaders.expiresHeader);
    if (expires != null) {
      try {
        return HttpDate.parse(expires);
      } on FormatException {
        /* Use the fallback TTL. */
      }
    }
    return now.add(const Duration(days: 7));
  }

  void close() => _client.close(force: true);
}
