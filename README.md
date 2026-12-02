# AI Study Platform

React + Vite frontend using Supabase Auth, PostgreSQL and private Supabase Storage.

## MVP included
- Student sign up, sign in and sign out through Supabase Auth
- Protected student workspace, dashboard and profile
- Private lecture PDF upload and lecture library
- Summary and quiz pages with clear pending status until a secure AI function is configured

## Setup
1. Run `supabase/migrations/202612020001_initial_schema.sql` in Supabase SQL Editor.
2. Set Vercel environment variables `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (publishable/anon key only).
3. Redeploy. Configure Supabase Auth Site URL and Redirect URLs with your Vercel domain.
4. Enable email/password sign-in in Supabase Auth.

## Local
```bash
cd frontend
npm install
npm run dev
```

AI summary and quiz generation still require a server-side function and a private OpenAI API key. Never expose service-role or OpenAI keys in VITE_ variables.
