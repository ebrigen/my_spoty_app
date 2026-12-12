enum ActivityStatus { started, success, error }

class ActivityEntry {
  final DateTime time;
  final String operation; // e.g. "Download", "Delete"
  final String subject; // song title
  final ActivityStatus status;
  final String? message;

  ActivityEntry({
    required this.operation,
    required this.subject,
    required this.status,
    this.message,
    DateTime? time,
  }) : time = time ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'time': time.toIso8601String(),
        'operation': operation,
        'subject': subject,
        'status': status.name,
        'message': message,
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
      );
}
