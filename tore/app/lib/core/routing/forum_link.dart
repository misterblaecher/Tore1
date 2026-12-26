import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _siteUrlOverride = String.fromEnvironment('TORE_SITE_URL');

/// Accueil du Forum TORÈ, relié à la même API que l'application.
String get forumHomeUrl {
  const site = _siteUrlOverride == ''
      ? 'https://tore-site.onrender.com'
      : _siteUrlOverride;
  return '${site.replaceFirst(RegExp(r'/+$'), '')}/forum';
}

/// Ouvre une page du Forum ; affiche un message si le lien est inutilisable.
Future<void> openForum(BuildContext context, String? url) async {
  final messenger = ScaffoldMessenger.of(context);
  final uri = Uri.tryParse((url ?? '').trim());
  var opened = false;
  if (uri != null &&
      {'http', 'https'}.contains(uri.scheme) &&
      uri.host.isNotEmpty) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
  }
  if (!opened) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Page Forum indisponible pour le moment.')));
  }
}
