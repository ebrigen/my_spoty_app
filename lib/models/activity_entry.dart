enum ActivityStatus { started, success, error, cancelled }

class ActivityEntry {
  final DateTime time;
  final String operation; // e.g. "Download", "Delete"
  final String subject; // song title
  final ActivityStatus status;
  final String? message;
  final String? songId; // lets the UI offer "Retry"

  ActivityEntry({
    required this.operation,
    required this.subject,
    required this.status,
    this.message,
    this.songId,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'operation': operation,
        'subject': subject,
        'status': status.name,
        'message': message,
        'songId': songId,
      };

  factory ActivityEntry.fromJson(Map<String, dynamic> j) => ActivityEntry(
        time: DateTime.tryParse(j['time'] as String? ?? ''),
        operation: j['operation'] as String? ?? '',
        subject: j['subject'] as String? ?? '',
        status: ActivityStatus.values.firstWhere(
          (s) => s.name == j['status'],
          orElse: () => ActivityStatus.error,
        ),
        message: j['message'] as String?,
        songId: j['songId'] as String?,
      );
}
