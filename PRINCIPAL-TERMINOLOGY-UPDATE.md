# JengaEdu Principal Terminology Update

The school leadership role is displayed as **Principal** throughout user-facing screens, reports, settings labels, and documentation. Deputy headteacher wording is presented as **Deputy Principal** where shown to users.

For backward compatibility, existing Supabase role values (`headteacher`, `deputy_headteacher`) and stored settings/signature keys (`headteacherName`, `headteacher`) are intentionally retained. Existing school accounts, permissions, signatures, and saved records therefore do not require a destructive role migration. A future role-key migration should be separately planned and tested against every deployed database and staff account.
