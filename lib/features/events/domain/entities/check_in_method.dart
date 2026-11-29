/// How a registered student checks in.
///
/// `location` shows only the confirm-by-location button.
/// `qr` shows only the scan button.
/// `both` shows both.
enum CheckInMethod {
  location,
  qr,
  both;

  String get dbValue => switch (this) {
    CheckInMethod.location => 'location',
    CheckInMethod.qr => 'qr',
    CheckInMethod.both => 'both',
  };

  bool get allowsLocation => this != CheckInMethod.qr;

  bool get allowsQr => this != CheckInMethod.location;

  /// A missing value keeps today's behaviour: both buttons.
  static CheckInMethod resolve(String? value) => switch (value) {
    'location' => CheckInMethod.location,
    'qr' => CheckInMethod.qr,
    _ => CheckInMethod.both,
  };
}
