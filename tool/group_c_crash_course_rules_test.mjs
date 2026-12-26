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
    await assertSucceeds(
      student.doc('entitlements/student1_mission-24-jan-99').get(),
    );
    await assertFails(
      student.doc('entitlements/someone-else_mission-24-jan-99').get(),
    );
    await assertFails(
      student.collection('entitlements').get(),
    );
    await assertFails(
      student.doc('entitlements/student1_mission-24-jan-99').set({ active: true }),
    );
    await assertSucceeds(student.doc('users/student1').get());
    await assertSucceeds(student.doc('users/student1/entitlements/product').get());
    await assertFails(student.doc('users/other').get());
    await assertFails(student.doc('users/other/entitlements/product').get());
    await assertFails(anonymous.doc('users/student1').get());
    await assertFails(anonymous.doc('users/student1/entitlements/product').get());
    await assertFails(student.doc('users/student1/entitlements/product').set({ unlocked: true }));
    await assertFails(student.doc('users/student1').set({
      hasGroupCCourse: true, activeCourses: ['product'],
    }));
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore().doc('users/student1').set({
        phoneNumber: '+910000000000', role: 'student', updatedAt: 'now',
        hasGroupCCourse: true, activeCourses: ['product'],
      });
    });
    await assertFails(student.doc('users/student1').update({ hasGroupCCourse: false }));
    await assertFails(student.doc('users/student1').delete());
    const phoneStudent = env.authenticatedContext('student1', {
      phone_number: '+910000000000',
    }).firestore();
    await assertFails(phoneStudent.doc('users/student1').set({
      hasGroupCCourse: false, activeCourses: ['product'],
    }));
    await assertSucceeds(phoneStudent.doc('users/student1').set({
      hasGroupCCourse: true, activeCourses: ['product'],
    }));
    await assertSucceeds(phoneStudent.doc('users/student1').set({
      phoneNumber: '+910000000000', role: 'student', updatedAt: 'now',
    }, { merge: true }));
    const sharedCollections = ['notes', 'mcqs', 'pyqs', 'pyq_videos', 'tests'];
    await env.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      for (const collection of sharedCollections) {
        const common = { published: true, status: 'published' };
        await db.doc(`${collection}/${collection}_group_b`).set({
          ...common,
          targetGroup: 'groupB',
          title: 'Group B',
        });
        await db.doc(`${collection}/${collection}_group_b_free`).set({
          ...common, targetGroup: 'groupB', isFreePreview: true,
          title: 'Group B free',
        });
        await db.doc(`${collection}/${collection}_group_c_paid`).set({
          ...common,
          targetGroup: 'groupC',
          title: 'Group C paid',
        });
        await db.doc(`${collection}/${collection}_group_c_free`).set({
          ...common,
          targetGroup: 'groupC',
          isFreePreview: true,
          title: 'Group C free',
        });
        await db.doc(`${collection}/${collection}_conflicting_exam`).set({
          ...common,
          targetGroup: 'groupB',
          examId: 'mpsc_group_c_prelims',
          title: 'Conflicting exam classification',
        });
        await db.doc(`${collection}/${collection}_conflicting_subject`).set({
          ...common,
          targetGroup: 'groupB',
          subjectId: 'group_c_starter_polity',
          title: 'Conflicting subject classification',
        });
        await db.doc(`${collection}/${collection}_conflicting_group`).set({
          ...common,
          targetGroup: 'groupB',
          groupId: 'groupC',
          title: 'Conflicting group classification',
        });
      }
      await db.doc('subjects/group_b_subject').set({
        examId: 'mpsc_group_b_combined',
        published: true,
      });
      await db.doc('subjects/conflicting_subject').set({
        examId: 'mpsc_group_b_combined',
        targetGroup: 'groupC',
        published: true,
      });
      await db.doc('subjects/group_c_subject_paid').set({
        examId: 'mpsc_group_c_prelims',
        published: true,
      });
      await db.doc('subjects/group_c_subject_free').set({
        examId: 'mpsc_group_c_prelims',
        published: true,
        isFreePreview: true,
      });
    });
    for (const collection of sharedCollections) {
      for (const suffix of ['exam', 'subject', 'group']) {
        await assertFails(
          student.doc(`${collection}/${collection}_conflicting_${suffix}`).get(),
        );
      }
      await assertSucceeds(
        student.doc(`${collection}/${collection}_group_b`).get(),
      );
      await assertFails(
        student.collection(collection)
          .where('targetGroup', '==', 'groupB')
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
      const freeGroupB = await assertSucceeds(
        student.collection(collection)
          .where('targetGroup', '==', 'groupB')
          .where('isFreePreview', '==', true)
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
      assert.deepEqual(freeGroupB.docs.map((doc) => doc.id), [`${collection}_group_b_free`]);
      const allFree = await assertSucceeds(
        student.collection(collection)
          .where('isFreePreview', '==', true)
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
      assert.deepEqual(allFree.docs.map((doc) => doc.id).sort(), [
        `${collection}_group_b_free`, `${collection}_group_c_free`,
      ]);
      const freeSnapshot = await assertSucceeds(
        student.collection(collection)
          .where('targetGroup', '==', 'groupC')
          .where('isFreePreview', '==', true)
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
      assert.equal(freeSnapshot.docs.length, 1);
      await assertFails(
        student.collection(collection)
          .where('targetGroup', '==', 'groupC')
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
    }
    await assertFails(student.doc('subjects/conflicting_subject').get());
    await assertSucceeds(student.doc('subjects/group_b_subject').get());
    await assertFails(
      student.collection('subjects')
        .where('examId', '==', 'mpsc_group_b_combined')
        .get(),
    );
    const freeSubjects = await assertSucceeds(
      student.collection('subjects')
        .where('examId', '==', 'mpsc_group_c_prelims')
        .where('isFreePreview', '==', true)
        .get(),
    );
    assert.equal(freeSubjects.docs.length, 1);
    await assertFails(
      student.collection('subjects')
        .where('examId', '==', 'mpsc_group_c_prelims')
        .get(),
    );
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
        if (path === 'crashCourses/group_c') {
          await assertSucceeds(student.doc(path).get());
        } else {
          await assertFails(student.doc(path).get());
        }
        await assertFails(anonymous.doc(path).get());
        await assertFails(student.doc(path).update({ title: 'unauthorized' }));
        await assertFails(student.doc(path).delete());
        await assertFails(anonymous.doc(path).delete());
      }

      await assertFails(student.collection(`${root}/subjects`).get());
      await assertFails(anonymous.collection(`${root}/subjects`).get());
      await assertFails(student.collection(`${subject}/chapters`).get());
      await assertFails(student.collection(`${chapter}/topics`).get());
      await assertSucceeds(
        student.collection(`${root}/subjects`)
          .where('isFreePreview', '==', true)
          .get(),
      );
    }

    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('students/student1/revisionCourses/mpsc_group_c_revision_40_day')
        .set({ startedAt: '2026-01-01T00:00:00.000Z' });
      await context.firestore()
        .doc('entitlements/student1_mission-24-jan-99')
        .set({
          uid: 'student1',
          batchId: 'mission-24-jan-99',
          unlocked: true,
        });
      await context.firestore()
        .doc('crashCourses/group_c/subjects/history/revisionNotes/free')
        .set({ isFreePreview: true, title: 'Free' });
      await context.firestore()
        .doc('crashCourses/group_c/subjects/history/revisionNotes/paid')
        .set({ title: 'Paid' });
    });
    await assertSucceeds(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/paid').get(),
    );
    for (const collection of sharedCollections) {
      const paidSnapshot = await assertSucceeds(
        student.collection(collection)
          .where('targetGroup', '==', 'groupC')
          .where('published', '==', true)
          .where('status', '==', 'published')
          .get(),
      );
      assert.equal(paidSnapshot.docs.length, 2);
    }
    const paidSubjects = await assertSucceeds(
      student.collection('subjects')
        .where('examId', '==', 'mpsc_group_c_prelims')
        .get(),
    );
    assert.equal(paidSubjects.docs.length, 2);
    const paidCourseNotes = await assertSucceeds(
      student.collection(
        'crashCourses/group_c/subjects/history/revisionNotes',
      ).get(),
    );
    assert.equal(paidCourseNotes.docs.length, 2);
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('entitlements/student1_mission-24-jan-99')
        .update({ status: null });
    });
    await assertFails(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/paid').get(),
    );
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('entitlements/student1_mission-24-jan-99')
        .update({ status: 'PAID' });
      await context.firestore()
        .doc('students/student1/revisionCourses/mpsc_group_c_revision_40_day')
        .update({ status: null });
    });
    await assertFails(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/paid').get(),
    );
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('students/student1/revisionCourses/mpsc_group_c_revision_40_day')
        .update({ status: 'PAID' });
    });
    await assertSucceeds(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/paid').get(),
    );
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('entitlements/student1_mission-24-jan-99')
        .delete();
    });
    await assertFails(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/paid').get(),
    );
    await env.withSecurityRulesDisabled(async (context) => {
      await context.firestore()
        .doc('students/student1/revisionCourses/mpsc_group_c_revision_40_day')
        .delete();
    });
    await assertFails(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/free').set(
        { title: 'tampered' },
      ),
    );
    await assertSucceeds(
      student.doc('crashCourses/group_c/subjects/history/revisionNotes/free').get(),
    );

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
