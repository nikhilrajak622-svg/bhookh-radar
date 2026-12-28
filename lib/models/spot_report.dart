/// Paas wale logon ke 3-tap quick reports.
enum SpotReportKind {
  open('open'),
  closed('closed'),
  crowded('crowded');

  const SpotReportKind(this.wireValue);

  /// Server ko jo text bhejna hai
  final String wireValue;
}
