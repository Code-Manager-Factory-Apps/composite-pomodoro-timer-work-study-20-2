import 'package:web/web.dart' as web;

/// Triggers a browser download for [relativeUrl] with [filename] on Web.
bool triggerBrowserDownload(String relativeUrl, String filename) {
  final anchor =
      web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = relativeUrl;
  anchor.download = filename;
  anchor.rel = 'noopener';
  anchor.click();
  return true;
}
