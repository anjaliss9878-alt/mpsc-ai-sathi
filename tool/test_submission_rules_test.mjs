import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import test from 'node:test';

const dir = dirname(fileURLToPath(import.meta.url));
const require = createRequire(resolve(dir, 'package.json'));
const { assertFails, assertSucceeds, initializeTestEnvironment } =
  require('@firebase/rules-unit-testing');

test('submission paths are private to the authenticated student', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-submission-rules',
    firestore: { rules: readFileSync(resolve(dir, '..', 'firestore.rules'), 'utf8') },
  });
  try {
    const alice = env.authenticatedContext('alice', { phone_number: '+15555550100' }).firestore();
    const bob = env.authenticatedContext('bob', { phone_number: '+15555550101' }).firestore();
    const anonymous = env.unauthenticatedContext().firestore();
    const paths = [
      'testAttempts/attempt',
      'testAttempts/attempt/mistakeBookChunks/0',
      'mistakeBook/question',
      'dailyGoals/today',
      'continueLearning/test',
      'testInProgress/test',
      'studyPlans/today',
      'syllabusProgress/chapter',
      'classroomProgress/chapter',
      'revisionCourses/group_c',
    ];
    await assertSucceeds(alice.runTransaction(async (tx) => {
      const marker = alice.doc('students/alice/testAttempts/attempt/mistakeBookChunks/0');
      const mistake = alice.doc('students/alice/mistakeBook/question');
      await tx.get(marker);
      await tx.get(mistake);
      tx.set(alice.doc('students/alice/testAttempts/attempt'), { score: 1 });
      tx.set(mistake, { mistakeCount: 1 });
      tx.set(marker, { recorded: true });
    }));
    for (const path of paths) {
      const own = alice.doc(`students/alice/${path}`);
      await assertSucceeds(own.set({ value: 1 }, { merge: true }));
      await assertSucceeds(own.get());
      await assertFails(bob.doc(`students/alice/${path}`).get());
      await assertFails(bob.doc(`students/alice/${path}`).set({ value: 2 }));
      await assertFails(anonymous.doc(`students/alice/${path}`).get());
    }
    await assertFails(alice.doc('notifications/no').set({ title: 'no' }));
    await assertFails(alice.doc('admin/alice').set({ role: 'admin' }));
    await assertFails(alice.doc('tests/no').set({ title: 'no' }));
  } finally {
    await env.cleanup();
  }
});
