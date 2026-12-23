import express from 'express';
import multer from 'multer';
import path from 'path';
import { supabase } from '../db/supabase.js';
import { uploadImage } from '../lib/storage.js';
import { requireAuth, requireOwner } from '../middleware/auth.js';

const router = express.Router();

const BUCKET = 'property-photos';
const MIME = { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp' };
const TYPES = ['APARTMENT', 'HOUSE', 'STUDIO', 'LAND', 'COMMERCIAL'];
const LISTINGS = ['RENT', 'SALE'];
const STATUSES = ['AVAILABLE', 'RENTED', 'ARCHIVED'];

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024, files: 5 },
});

// Format attendu par Property.fromJson (Flutter)
// owner_properties n'a pas de colonne "status" : on utilise is_archived.
const toDto = (p) => {
  const images = Array.isArray(p.image_urls) && p.image_urls.length
    ? p.image_urls
    : (p.image_url ? [p.image_url] : []);
  return {
    id: p.id,
    title: p.title,
    description: p.description,
    price: Number(p.price),
    neighborhood: p.neighborhood,
    city: p.city,
    propertyType: p.property_type,
    listingType: p.listing_type || 'RENT',
    status: p.is_archived === true ? 'ARCHIVED' : 'AVAILABLE',
    isArchived: p.is_archived === true,
    visitCount: p.visit_count ?? 0,
    images,
    imageUrl: p.image_url || images[0] || '',
  };
};

// ---------- ANNONCES PUBLIQUES ----------
router.get('/public', async (req, res) => {
  const { data, error } = await supabase
    .from('owner_properties')
    .select(
      'id, title, description, price, neighborhood, city, property_type, listing_type, image_url, image_urls, visit_count, is_archived',
    )
    .eq('is_archived', false)
    .order('created_at', { ascending: false });

  if (error) {
    console.error('GET /properties/public', error);
    return res.status(500).json({
      success: false,
      message: 'Impossible de charger les annonces.',
    });
  }

  return res.json({ success: true, properties: (data || []).map(toDto) });
});

// ---------- LISTE DES ANNONCES DU PROPRIÉTAIRE ----------
router.get('/', requireAuth, requireOwner, async (req, res) => {
  const { data, error } = await supabase
    .from('owner_properties')
    .select('*')
    .eq('owner_id', req.user.id)
    .order('created_at', { ascending: false });

  if (error) {
    console.error('GET /properties', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les annonces.' });
  }

  return res.json({ success: true, properties: (data || []).map(toDto) });
});

// ---------- CRÉER UNE ANNONCE ----------
router.post('/', requireAuth, requireOwner, upload.array('images', 5), async (req, res) => {
  try {
    const b = req.body;
    const price = Number(b.price);

    const missing = [];
    if (!b.title?.trim()) missing.push('titre');
    if (!(price > 0)) missing.push('prix');
    if (!b.neighborhood?.trim()) missing.push('quartier');
    if (!b.city?.trim()) missing.push('ville');
    if (!TYPES.includes(b.propertyType)) missing.push('type de bien');
    if (!b.exactAddress?.trim()) missing.push('adresse exacte');
    if (!req.files?.length) missing.push('au moins une photo');
    if (missing.length) {
      console.log('POST /properties refusé. body =', b, 'fichiers =', req.files?.length);
      return res.status(400).json({
        success: false,
        message: `Champs manquants ou invalides : ${missing.join(', ')}.`,
      });
    }
    const listingType = LISTINGS.includes(b.listingType) ? b.listingType : 'RENT';

    for (const f of req.files) {
      if (!MIME[path.extname(f.originalname).toLowerCase()]) {
        return res.status(400).json({ success: false, message: 'Photos acceptées : JPG, PNG, WEBP.' });
      }
    }

    // Upload des photos -> URLs publiques (stockées dans image_url + image_urls)
    const urls = [];
    for (const f of req.files) {
      const ext = path.extname(f.originalname).toLowerCase();
      const url = await uploadImage(BUCKET, req.user.id, f.buffer, MIME[ext]);
      urls.push(url);
    }

    const lat = parseFloat(b.latitude);
    const lng = parseFloat(b.longitude);

    const { data, error } = await supabase
      .from('owner_properties')
      .insert({
        owner_id: req.user.id,
        title: b.title.trim(),
        description: b.description?.trim() || null,
        price,
        neighborhood: b.neighborhood.trim(),
        city: b.city.trim(),
        property_type: b.propertyType,
        listing_type: listingType,
        exact_address: b.exactAddress.trim(),
        latitude: Number.isNaN(lat) ? null : lat,
        longitude: Number.isNaN(lng) ? null : lng,
        image_url: urls[0],
        image_urls: urls,
        is_archived: false,
      })
      .select()
      .single();
    if (error) throw error;

    res.status(201).json({ success: true, property: toDto(data) });
  } catch (err) {
    console.error('POST /properties', err);
    res.status(500).json({ success: false, message: err.message || 'Enregistrement impossible.' });
  }
});

// ---------- ARCHIVER / DÉSARCHIVER ----------
// owner_properties n'a pas de colonne "status" : AVAILABLE/RENTED -> is_archived=false,
// ARCHIVED -> is_archived=true.
router.patch('/:id/status', requireAuth, requireOwner, express.json(), async (req, res) => {
  const { status } = req.body;
  if (!STATUSES.includes(status)) {
    return res.status(400).json({ success: false, message: 'Statut invalide.' });
  }
  const { data, error } = await supabase
    .from('owner_properties')
    .update({
      is_archived: status === 'ARCHIVED',
      updated_at: new Date().toISOString(),
    })
    .eq('id', req.params.id)
    .eq('owner_id', req.user.id)
    .select()
    .maybeSingle();
  if (error) return res.status(500).json({ success: false, message: error.message });
  if (!data) return res.status(404).json({ success: false, message: 'Annonce introuvable.' });
  res.json({ success: true, property: toDto(data) });
});

export default router;
