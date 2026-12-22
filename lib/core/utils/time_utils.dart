String formatArrivalTime(int addMinutes) {
  final t = DateTime.now().add(Duration(minutes: addMinutes));
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

String formatWon(int amount) {
  if (amount == 0) return 'Free';
  return '₩${amount.toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
}

String savedAgo(DateTime savedAt) {
  final d = DateTime.now().difference(savedAt).inMinutes;
  if (d < 60)   return '${d}m ago';
  if (d < 1440) return '${d ~/ 60}h ago';
  return '${d ~/ 1440}d ago';
}
