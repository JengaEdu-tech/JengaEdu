# JengaEdu Sponsor Board — Creator-only publishing

- Existing website colours and sponsor-board styling are unchanged.
- School workspaces and public visitors can view verified sponsor entries.
- School staff cannot add, edit, or delete sponsor entries from the website.
- Sponsor entries are published by the JengaEdu platform creator through Supabase SQL Editor only.

## Apply the SQL migration

In Supabase Dashboard → SQL Editor, run:

`Supabase/migration/202612130002_creator_only_sponsor_publishing.sql`

This removes the school-member write policy and revokes client write grants. It leaves public read access limited to rows where `verified = true`.

## Publish a sponsor

Find the correct school ID:

```sql
select id, name from public.schools order by name;
```

Then insert the verified sponsor using the actual school ID:

```sql
insert into public.jengaedu_sponsor_board
  (school_id, school_name, sponsor_name, category, contribution,
   acknowledged_on, notes, verified)
values
  ('PASTE-REAL-SCHOOL-UUID-HERE', 'School name', 'Sponsor name',
   'NGO', 'Describe the documented support', current_date,
   'Optional public note', true);
```

Use categories such as `NG-CDF`, `County Government`, `National Government`, `NGO`, `Business`, or `Community Group`. Publish only accurate acknowledgements with appropriate consent. Do not publish personal contact details.

To unpublish an entry, set `verified = false` or delete it in SQL Editor. Never give the website anon/publishable key write permissions for this table.
