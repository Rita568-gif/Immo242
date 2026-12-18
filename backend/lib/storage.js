import crypto from 'crypto';
import { supabase } from '../db/supabase.js';

const MIME_EXTENSIONS = {
  'image/jpeg': 'jpg',
  'image/jpg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
};

export function isAllowedImage(mimetype) {
  return Object.prototype.hasOwnProperty.call(MIME_EXTENSIONS, mimetype);
}

/**
 * Upload un buffer image dans un bucket Supabase Storage public.
 * Retourne l'URL publique du fichier.
 */
export async function uploadImage(bucket, folder, buffer, mimetype) {
  const ext = MIME_EXTENSIONS[mimetype] || 'jpg';
  const filename = `${folder}/${Date.now()}-${crypto.randomUUID()}.${ext}`;

  const { error } = await supabase.storage
    .from(bucket)
    .upload(filename, buffer, {
      contentType: mimetype,
      upsert: false,
    });

  if (error) {
    throw new Error(`Échec upload Storage: ${error.message}`);
  }

  const { data } = supabase.storage.from(bucket).getPublicUrl(filename);
  return data.publicUrl;
}
