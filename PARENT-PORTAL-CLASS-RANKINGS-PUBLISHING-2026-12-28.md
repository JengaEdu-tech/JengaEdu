# JengaEdu Parent Portal — Class Rankings Publishing

- Added a **Publish This Class Ranking to Parents Website** action to the Rankings screen.
- Publishes the currently selected class and assessment as a school-wide `class_ranking` document in `parent_portal_publications` (`learner_id = NULL`).
- Re-publishing the same class/assessment title updates the existing published item instead of creating duplicates.
- Parent portal groups published class rankings in a dedicated **Published class rankings** section, separate from fee statements and school notices.
- Existing `get_public_parent_publications` lookup already returns published school-wide records (`learner_id IS NULL`) after learner identity verification; no database migration is required when the existing Parents Website publications migration has been applied.

## How to publish
1. Open **Rankings** in the School Management System.
2. Select the assessment and class, then click **Show Analysis**.
3. Click **Publish This Class Ranking to Parents Website**.
4. Parents select their school and verify a learner to see the **Published class rankings** section, then print/save the ranking.
