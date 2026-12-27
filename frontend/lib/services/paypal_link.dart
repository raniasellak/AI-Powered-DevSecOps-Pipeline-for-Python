/// Lien d'approbation PayPal renvoyé par l'API (P4).
///
/// On n'ouvre qu'un lien https sur paypal.com ou un de ses vrais
/// sous-domaines : « fauxpaypal.com » ou « paypal.com.evil.io » sont refusés,
/// ce qui empêche une redirection vers un faux site de paiement.
bool isTrustedPayPalUrl(String? raw) {
  final url = Uri.tryParse(raw ?? '');
  if (url == null || url.scheme != 'https' || url.userInfo.isNotEmpty) {
    return false;
  }
  final host = url.host.toLowerCase();
  return host == 'paypal.com' || host.endsWith('.paypal.com');
}
