# JengaEdu sign-in phone-number change

- Removed the phone-number field from the school sign-in screen.
- Sign-in now requires only the registered email address and password.
- Removed the sign-in-time phone validation and metadata update; logging in no longer overwrites the school's contact number.
- Kept the administrator phone number on the school registration form.
- Registration stores the normalized Kenyan contact number in Supabase Auth user metadata as both `phone` and `contact_phone`, alongside the school name and administrator name. The platform creator can inspect this in Supabase Dashboard → Authentication → Users → select the school account → User Metadata.
- No database schema or existing school records are changed.
