import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import test from 'node:test';
import assert from 'node:assert/strict';

const toolDir = dirname(fileURLToPath(import.meta.url));
const require = createRequire(resolve(toolDir, 'package.json'));
const { assertFails, assertSucceeds, initializeTestEnvironment } =
  require('@firebase/rules-unit-testing');
const rules = readFileSync(resolve(toolDir, '..', 'firestore.rules'), 'utf8');

test('both crash-course paths enforce signed-in reads and admin writes', async () => {
  const env = await initializeTestEnvironment({
    projectId: 'demo-group-c-rules',
    firestore: { rules },
  });
  try {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore().doc('admin/admin1').set({ role: 'admin' });
      await context.firestore().doc('admins/legacy1').set({ email: 'legacy@example.test' });
      await context.firestore().doc('students/student1').set({ role: 'admin' });
    });

    const admin = env.authenticatedContext('admin1').firestore();
    const legacy = env.authenticatedContext('legacy1').firestore();
    // An email matching an allow-list entry and a self-editable student role
    // must not grant the UID associated with that email admin permissions.
    const student = env.authenticatedContext('student1', {
      email: 'legacy@example.test',
      email_verified: true,
    }).firestore();
    const anonymous = env.unauthenticatedContext().firestore();
    await assertFails(student.doc('admin/student1').set({ role: 'admin' }));
    await assertFails(student.doc('admins/student1').set({ role: 'admin' }));
    await assertFails(student.doc('admin/admin1').get());
    await assertSucceeds(student.doc('students/student1').update({ role: 'admin' }));
    await assertFails(student.doc('notifications/test').set({ title: 'no' }));
    await assertFails(student.doc('notifications/test').get());
    await assertSucceeds(legacy.doc('subjects/legacy-admin').set({ title: 'yes' }));
    for (const root of ['crashCourses/group_c', 'group_c_crash_courses/group_c']) {
      const subject = `${root}/subjects/history`;
      const chapter = `${subject}/chapters/modern_india`;
      const topic = `${chapter}/topics/congress`;
      const deeper = `${topic}/details/example`;
      const paths = root.startsWith('group_c_crash_courses/')
        ? [root, subject, chapter, topic, deeper]
        : [root, subject, chapter, topic];

      for (const path of paths) {
        await assertSucceeds(admin.doc(path).set({ title: path, order: 0 }));
        await assertSucceeds(student.doc(path).get());
        await assertFails(anonymous.doc(path).get());
        await assertFails(student.doc(path).update({ title: 'unauthorized' }));
        await assertFails(student.doc(path).delete());
        await assertFails(anonymous.doc(path).delete());
      }

      const subjects = await assertSucceeds(
        student.collection(`${root}/subjects`).orderBy('order').get(),
      );
      assert.deepEqual(subjects.docs.map((doc) => doc.id), ['history']);
      await assertFails(anonymous.collection(`${root}/subjects`).get());
      await assertSucceeds(student.collection(`${subject}/chapters`).get());
      await assertSucceeds(student.collection(`${chapter}/topics`).get());
    }

    await assertFails(student.doc('subjects/unrelated').set({ title: 'no' }));
    await assertFails(student.doc('crashCourses/group_c/subjects/new').set({ title: 'no' }));
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore().doc('admin/admin1').delete();
    });
    await assertFails(admin.doc('crashCourses/group_c/subjects/new').set({ title: 'no' }));
  } finally {
    await env.cleanup();
  }
});
