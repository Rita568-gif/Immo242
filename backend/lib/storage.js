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

const SIGNED_URL_TTL_SECONDS = 60 * 60; // 1 heure

/**
 * Upload un buffer image dans un bucket Supabase Storage.
 * Retourne le chemin (path) de l'objet dans le bucket.
 */
export async function uploadFile(bucket, folder, buffer, mimetype) {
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

  return filename;
}

/**
 * Upload une image dans un bucket PUBLIC et retourne son URL publique.
 */
export async function uploadImage(bucket, folder, buffer, mimetype) {
  const filename = await uploadFile(bucket, folder, buffer, mimetype);
  const { data } = supabase.storage.from(bucket).getPublicUrl(filename);
  return data.publicUrl;
}

/**
 * Génère une URL signée temporaire pour un objet d'un bucket PRIVÉ.
 * Retourne null si l'objet est introuvable.
 */
export async function createSignedUrl(bucket, path, expiresInSeconds = SIGNED_URL_TTL_SECONDS) {
  if (!path) return null;
  const { data, error } = await supabase.storage
    .from(bucket)
    .createSignedUrl(path, expiresInSeconds);
  if (error) {
    console.error('Erreur URL signée:', error.message);
    return null;
  }
  return data.signedUrl;
}
