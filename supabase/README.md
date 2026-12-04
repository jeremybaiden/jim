# Supabase setup for Jim

Project: `auntie-ceci` (ref `kgfijzevpcbcbdrcmszo`, Canada Central), shared with Auntie Ceci. One account works for both apps.

| What | Details |
|---|---|
| Table `jim_items` | One row per saved item (workout, session, custom exercise, settings, body weight, photo record). Columns: `user_id`, `id`, `type`, `data` (jsonb), `updated_at`. Row-level security: each person can only read, add, change and delete their own rows. Rows are deleted automatically if the account is deleted. |
| Table `jim_feedback` | Messages from More → Feedback: `type`, `rating`, `message`, optional `contact`, plus app language, screen and device. Anyone (guests too) can add a row; nobody can read rows through the app or API. Read them in the dashboard: **Table Editor → jim_feedback**. |
| Table `jim_social` | Friends (added with `jim_friends.sql`): the name friends see and the summary they can see (daily workout/set/volume/PR/cardio counts for ~4 months, monthly totals for 2 years, streak, last 8 session names, best lifts unless hidden). Built on the person's device; never notes, photos or body weight. Read by friends only through `jim_friends_list()`. |
| Table `jim_invites` | Private one-time invite codes (8 characters, unique forever; used ones are kept and never reissued). Each works once, for one friend, expires after 24 hours, and can be cancelled. No limit on how many codes someone makes. |
| Table `jim_friends` | Friend links (`a` < `b`, `invited_by`), made when someone uses an invite code. Both people must have turned on friends. People can read only their own links. |
| Functions | `jim_social_save`, `jim_invite_new(replace)`, `jim_invite_cancel`, `jim_invites_mine`, `jim_friend_add(code)`, `jim_friend_remove`, `jim_friends_list`, `jim_social_delete`. Signed-in users only. Limit 200 friends. All rows go away if the account is deleted; "Delete my data" and "Stop sharing" remove friend data and cancel codes. |
| Bucket `jim-photos` | Private. JPEG/PNG/WebP up to 10 MB. Each person can only upload, view and delete files inside a folder named after their user id. Photos are shown with short-lived signed links. |

## Settings needed in the Supabase dashboard

1. **Authentication → URL Configuration → Redirect URLs**: add `https://jeremybaiden.github.io/jim/` (keep the Auntie Ceci one).
2. **Authentication → Sign In / Providers → Google**: turn on and add the Google OAuth client ID and secret (shared with Auntie Ceci). Until then the Google button shows a message and people can use the email link or continue as guests.
