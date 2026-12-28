// This endpoint belongs ONLY to the dedicated Agent Office Supabase project.
import { deleteAccount } from './handler.ts';

Deno.serve(req => deleteAccount(req, {
  url: Deno.env.get('SUPABASE_URL') ?? '',
  anon: Deno.env.get('SUPABASE_ANON_KEY') ?? '',
  admin: Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  webOrigin: Deno.env.get('AGENT_OFFICE_DELETION_WEB_ORIGIN') ?? '',
}));
