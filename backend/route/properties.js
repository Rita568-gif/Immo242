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
const toDto = (p) => ({
  id: p.id,
  title: p.title,
  description: p.description,
  price: Number(p.price),
  neighborhood: p.neighborhood,
  city: p.city,
  propertyType: p.property_type,
  listingType: p.listing_type,
  status: p.status,
  visitCount: p.visit_count ?? 0,
  isVerified: p.is_verified,
  images: p.images || [],
  imageUrl: (p.images && p.images[0]) || '',
});

// ---------- LISTE DES ANNONCES DU PROPRIÉTAIRE ----------
router.get('/', requireAuth, requireOwner, async (req, res) => {
  const { data, error } = await supabase
    .from('properties')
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

    // Message précis au lieu du générique "champs obligatoires"
    const missing = [];
    if (!b.title?.trim()) missing.push('titre');
    if (!(price > 0)) missing.push('prix');
    if (!b.neighborhood?.trim()) missing.push('quartier');
    if (!b.city?.trim()) missing.push('ville');
    if (!TYPES.includes(b.propertyType)) missing.push('type de bien');
    if (!b.exactAddress?.trim()) missing.push('adresse exacte');
    if (!req.files?.length) missing.push('au moins une photo');
    if (missing.length) {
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

    // contact_phone est NOT NULL : on le prend dans le profil du propriétaire
    const { data: owner, error: ownerErr } = await supabase
      .from('users')
      .select('phone_number, is_identity_verified')
      .eq('id', req.user.id)
      .single();
    if (ownerErr) throw ownerErr;
    const contactPhone = owner?.phone_number || b.contactPhone;
    if (!contactPhone) {
      return res.status(400).json({
        success: false,
        message: 'Numéro de téléphone manquant sur votre profil.',
      });
    }

    // Upload des photos -> URLs publiques (stockées dans images jsonb)
    const urls = [];
    for (const f of req.files) {
      const ext = path.extname(f.originalname).toLowerCase();
      const url = await uploadImage(BUCKET, req.user.id, f.buffer, MIME[ext]);
      urls.push(url);
    }

    const row = {
      owner_id: req.user.id,
      landlord_id: req.user.id,
      title: b.title.trim(),
      description: b.description?.trim() || null,
      property_type: b.propertyType,
      type: b.propertyType,
      listing_type: listingType,
      price,
      price_xaf: price,
      neighborhood: b.neighborhood.trim(),
      city: b.city.trim(),
      exact_address: b.exactAddress.trim(),
      contact_phone: contactPhone,
      images: urls,
      photos_public: urls,
      is_verified: owner?.is_identity_verified === true,
    };
    // GPS optionnel; stored as coordinates to avoid requiring PostGIS.
    const lat = parseFloat(b.latitude);
    const lng = parseFloat(b.longitude);
    if (!Number.isNaN(lat) && !Number.isNaN(lng)) {
      row.latitude = lat;
      row.longitude = lng;
    }

    const { data, error } = await supabase.from('properties').insert(row).select().single();
    if (error) throw error;

    res.status(201).json({ success: true, property: toDto(data) });
  } catch (err) {
    console.error('POST /properties', err);
    res.status(500).json({ success: false, message: err.message || 'Enregistrement impossible.' });
  }
});

// ---------- CHANGER LE STATUT : AVAILABLE | RENTED | ARCHIVED ----------
router.patch('/:id/status', requireAuth, requireOwner, express.json(), async (req, res) => {
  const { status } = req.body;
  if (!STATUSES.includes(status)) {
    return res.status(400).json({ success: false, message: 'Statut invalide.' });
  }
  const { data, error } = await supabase
    .from('properties')
    .update({ status, updated_at: new Date().toISOString() })
    .eq('id', req.params.id)
    .eq('owner_id', req.user.id) // un propriétaire ne modifie que ses biens
    .select()
    .maybeSingle();
  if (error) return res.status(500).json({ success: false, message: error.message });
  if (!data) return res.status(404).json({ success: false, message: 'Annonce introuvable.' });
  res.json({ success: true, property: toDto(data) });
});

export default router;
