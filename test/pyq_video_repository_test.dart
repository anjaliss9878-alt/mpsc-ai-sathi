import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';
import 'package:mpsc_combine_ai/services/pyq_video_repository.dart';

void main() {
  test('video manager repository writes and reads YouTube metadata', () async {
    final firestore = FakeFirebaseFirestore();
    final repository = PyqVideoRepository(firestore: firestore);
    final video = PyqVideoItem(
      id: '',
      title: 'History PYQ explanation',
      subject: 'History',
      subjectId: 'history',
      year: 2024,
      topic: 'Modern India',
      description: 'Detailed explanation',
      videoUrl: 'https://www.youtube.com/shorts/abc123XYZ00',
    );

    final id = await repository.add(video);
    final published = await repository.watchPublished().first;

    expect(id, isNotEmpty);
    expect(published, hasLength(1));
    expect(published.single.title, video.title);
    expect(published.single.subject, video.subject);
    expect(published.single.year, 2024);
    expect(published.single.topic, video.topic);
    expect(published.single.description, video.description);
    expect(published.single.videoUrl, video.videoUrl);
  });
}
