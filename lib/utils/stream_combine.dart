import 'dart:async';

Stream<T> withInitialValue<T>(Stream<T> stream, T initialValue) async* {
  yield initialValue;
  yield* stream;
}

Stream<R> combineLatest2<A, B, R>(
  Stream<A> first,
  Stream<B> second,
  R Function(A, B) combine,
) => Stream<R>.multi((controller) {
  A? firstValue;
  B? secondValue;
  var hasFirstValue = false;
  var hasSecondValue = false;
  var completed = 0;
  late final StreamSubscription<A> firstSubscription;
  late final StreamSubscription<B> secondSubscription;

  void emitIfReady() {
    if (hasFirstValue && hasSecondValue) {
      controller.add(combine(firstValue as A, secondValue as B));
    }
  }

  void onDone() {
    completed++;
    if (completed == 2) controller.close();
  }

  firstSubscription = first.listen(
    (value) {
      firstValue = value;
      hasFirstValue = true;
      emitIfReady();
    },
    onError: (Object error, StackTrace stackTrace) {
      controller.addError(error, stackTrace);
    },
    onDone: onDone,
  );
  secondSubscription = second.listen(
    (value) {
      secondValue = value;
      hasSecondValue = true;
      emitIfReady();
    },
    onError: (Object error, StackTrace stackTrace) {
      controller.addError(error, stackTrace);
    },
    onDone: onDone,
  );
  controller.onCancel = () async {
    await firstSubscription.cancel();
    await secondSubscription.cancel();
  };
});

Stream<List<List<T>>> combineLatestLists<T>(
  List<Stream<List<T>>> streams,
) {
  if (streams.isEmpty) return Stream.value(const []);
  return Stream<List<List<T>>>.multi((controller) {
    final values = List<List<T>?>.filled(streams.length, List<T>.empty());
    final subscriptions = <StreamSubscription<List<T>>>[];
    var completed = 0;

    void emitIfReady() {
      if (values.every((value) => value != null)) {
        controller.add([for (final value in values) value!]);
      }
    }

    emitIfReady();
    for (var index = 0; index < streams.length; index++) {
      subscriptions.add(
        streams[index].listen(
          (value) {
            values[index] = value;
            emitIfReady();
          },
          onError: (Object error, StackTrace stackTrace) {
            controller.addError(error, stackTrace);
          },
          onDone: () {
            completed++;
            if (completed == streams.length) controller.close();
          },
        ),
      );
    }
    controller.onCancel = () async {
      await Future.wait(
        subscriptions.map((subscription) => subscription.cancel()),
      );
    };
  });
}
