import { createClient } from '@supabase/supabase-js';
import dotenv from 'dotenv';

dotenv.config();

const supabaseUrl = process.env.SUPABASE_URL;
const supabaseKey =
  process.env.SUPABASE_SECRET_KEY ||
  process.env.SUPABASE_SERVICE_ROLE_KEY;

if (!supabaseUrl) {
  throw new Error('SUPABASE_URL est requis dans backend/.env');
}
if (!supabaseKey) {
  throw new Error(
    'SUPABASE_SECRET_KEY ou SUPABASE_SERVICE_ROLE_KEY est requis côté serveur. ' +
      'Une clé publishable ne permet pas au backend de gérer les annonces.',
  );
}

export const supabase = createClient(supabaseUrl, supabaseKey);