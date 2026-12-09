import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mpsc_combine_ai/models/pyq_video_item.dart';

class PyqVideoRepository {
  PyqVideoRepository({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  FirebaseFirestore get firestore => _firestore;

  static const String collection = 'pyq_videos';

  CollectionReference<Map<String, dynamic>> get _ref =>
      _firestore.collection(collection);

  Stream<List<PyqVideoItem>> watchAll() => _ref.snapshots().map((snapshot) {
    final items =
        snapshot.docs
            .map((doc) => PyqVideoItem.fromMap(doc.data(), doc.id))
            .toList()
          ..sort((a, b) {
            final order = a.order.compareTo(b.order);
            return order != 0 ? order : a.title.compareTo(b.title);
          });
    return items;
  });

  Stream<List<PyqVideoItem>> watchPublished() =>
      _ref.where('published', isEqualTo: true).snapshots().map((snapshot) {
        final items =
            snapshot.docs
                .map((doc) => PyqVideoItem.fromMap(doc.data(), doc.id))
                .where((item) => item.isStudentVisible)
                .toList()
              ..sort((a, b) {
                final order = a.order.compareTo(b.order);
                return order != 0 ? order : a.title.compareTo(b.title);
              });
        return items;
      });

  Future<String> add(PyqVideoItem item) async {
    final document = await _ref.add(item.toMap());
    return document.id;
  }

  Future<void> update(PyqVideoItem item) async {
    await _ref.doc(item.id).set(item.toMap(), SetOptions(merge: true));
  }

  Future<void> delete(String id) async {
    await _ref.doc(id).delete();
  }
}

final PyqVideoRepository pyqVideoRepository = PyqVideoRepository();
