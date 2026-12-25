# JengaEdu — Bulk Learner Promotion

## What was added
- A **Bulk Promote Learners** action in Learner Register.
- Promotion review by source class, destination class and academic year.
- A learner-by-learner selection list; repeaters can be retained in their current class.
- Final approval restricted to the school administrator, headteacher or deputy headteacher.
- Grade 9 → Grade 10 is blocked because Grade 10 placement/admission is a separate process.
- Grade 12 is excluded from this promotion workflow.
- Existing learner identity and admission details, stream, photos, marks, attendance, fee records and reports are not deleted or recreated; the learner's class is updated.
- A permanent promotion-history entry and audit-log entry for each approved batch.
- Promotion history can be opened from Learner Register.
- Promotion history is included in the existing shared school-state sync and offline-save queue; no new SQL table or Supabase migration is required.

## GitHub deployment
1. Download and extract `JengaEdu-bulk-learner-promotion.zip`.
2. Open the extracted `JengaEdu-main` folder.
3. In your GitHub repository, open the existing `app.js` file.
4. Replace its entire contents with the `app.js` from this ZIP. Do not append the new code to the old file.
5. Commit the change to the branch used by GitHub Pages (usually `main`).
6. Wait for GitHub Pages to finish deploying, then refresh JengaEdu. If the old interface remains, clear the browser cache or open the site in a private tab.

## Using the feature
1. Sign in to the correct school workspace using an authorised school administrator, headteacher or deputy-headteacher account.
2. Open **Learner Management → Learner Register**.
3. Select **Bulk Promote Learners**.
4. Choose the source class, target class, current academic year and next academic year.
5. Select **Review eligible learners**. Untick learners who should not move, or set their decision to **Retain / repeat class**.
6. Check the list carefully, then select **Approve & Save Promotion** and confirm.
7. Open **Promotion History** to review the saved record.

## Important deployment notes
- This feature uses the existing `school_state_shared` JSON data and the app's record-level cloud patch/offline queue. There is no separate SQL migration to run for this feature.
- Test first with a small number of learners in a non-production/test school workspace.
- After an offline promotion, keep the device/browser data and allow it to reconnect so the queued changes can sync. Do not clear browser data while sync is pending.
- Grade 9 learners must go through the separate Grade 10 placement/admission workflow. Grade 12 leavers are not bulk-promoted.
