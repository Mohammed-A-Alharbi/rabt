import '../l10n/l10n.dart';

/// The two ways the phone can reach the computer. Both can be open at the
/// same time.
enum Transport {
  wifi,
  usb;

  String get label => this == Transport.wifi ? 'Wi-Fi' : 'USB';
}

/// Things the phone can do. Each one can be routed over its own transport,
/// e.g. the touchpad over Wi-Fi while the mic and camera use the USB cable.
enum Feature {
  input,
  microphone,
  camera;

  String get label => switch (this) {
    Feature.input => tr.featureInput,
    Feature.microphone => tr.featureMicrophone,
    Feature.camera => tr.featureCamera,
  };
}

/// Which transport a feature prefers.
enum LinkRoute {
  /// USB when it is connected (lower latency), otherwise Wi-Fi.
  auto,
  wifi,
  usb;

  String get label => switch (this) {
    LinkRoute.auto => tr.routeAuto,
    LinkRoute.wifi => 'Wi-Fi',
    LinkRoute.usb => 'USB',
  };

  static LinkRoute parse(String? s) =>
      LinkRoute.values.firstWhere((r) => r.name == s, orElse: () => LinkRoute.auto);
}
