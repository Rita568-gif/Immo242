import express from 'express';
import jwt from 'jsonwebtoken';
import multer from 'multer';
import { supabase } from '../db/supabase.js';
import { uploadImage, isAllowedImage } from '../lib/storage.js';

const router = express.Router();
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret) {
  throw new Error('JWT_SECRET est requis dans backend/.env');
}

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024 }, // 5 Mo par image
  fileFilter: (req, file, cb) => {
    if (isAllowedImage(file.mimetype)) {
      cb(null, true);
    } else {
      const error = new Error('Format d’image non supporté (JPEG, PNG, WebP, GIF).');
      error.statusCode = 400;
      cb(error);
    }
  },
});

const PROPERTY_FIELDS =
  'id, title, description, price, neighborhood, city, property_type, listing_type, exact_address, latitude, longitude, visit_count, image_url, image_urls, is_archived';

function requireOwner(req, res, next) {
  const authorization = req.get('authorization') || '';
  const token = authorization.startsWith('Bearer ')
    ? authorization.slice(7)
    : null;

  if (!token) {
    return res.status(401).json({
      success: false,
      message: 'Authentification requise.'
    });
  }

  try {
    const user = jwt.verify(
      token,
      jwtSecret
    );

    if (user.role !== 'LANDLORD' || typeof user.userId !== 'string') {
      return res.status(403).json({
        success: false,
        message: 'Accès réservé aux propriétaires.'
      });
    }

    req.ownerId = user.userId;
    return next();
  } catch {
    return res.status(401).json({
      success: false,
      message: 'Session invalide. Veuillez vous reconnecter.'
    });
  }
}

router.use(requireOwner);

router.get('/', async (req, res) => {
  const { data, error } = await supabase
    .from('owner_properties')
    .select(PROPERTY_FIELDS)
    .eq('owner_id', req.ownerId)
    .order('created_at', { ascending: false });

  if (error) {
    console.error('Erreur lecture logements:', error);
    return res.status(500).json({
      success: false,
      message: 'Impossible de charger les logements.'
    });
  }

  return res.json({ success: true, properties: data });
});

router.post('/', upload.array('images', 5), async (req, res) => {
  const title = String(req.body?.title || '').trim();
  const description = String(req.body?.description || '').trim() || null;
  const neighborhood = String(req.body?.neighborhood || '').trim();
  const city = String(req.body?.city || '').trim();
  const propertyType = String(req.body?.propertyType || '').trim();
  const listingType = String(req.body?.listingType || 'RENT').trim().toUpperCase();
  const exactAddress = String(req.body?.exactAddress || '').trim() || null;
  const imageUrl = String(req.body?.imageUrl || '').trim();
  const price = Number(req.body?.price);

  const latitude = req.body?.latitude === undefined || req.body?.latitude === ''
    ? null
    : Number(req.body.latitude);
  const longitude = req.body?.longitude === undefined || req.body?.longitude === ''
    ? null
    : Number(req.body.longitude);

  if (latitude !== null && (!Number.isFinite(latitude) || latitude < -90 || latitude > 90)) {
    return res.status(400).json({ success: false, message: 'Latitude invalide.' });
  }
  if (longitude !== null && (!Number.isFinite(longitude) || longitude < -180 || longitude > 180)) {
    return res.status(400).json({ success: false, message: 'Longitude invalide.' });
  }
  if (!['RENT', 'SALE'].includes(listingType)) {
    return res.status(400).json({ success: false, message: 'Type d’annonce invalide (RENT ou SALE).' });
  }

  if (!title || !neighborhood || !city || !propertyType) {
    return res.status(400).json({
      success: false,
      message: 'Tous les champs obligatoires doivent être renseignés.'
    });
  }

  if (!Number.isFinite(price) || price <= 0) {
    return res.status(400).json({
      success: false,
      message: 'Le loyer doit être un nombre supérieur à zéro.'
    });
  }

  if (imageUrl) {
    try {
      const parsedImageUrl = new URL(imageUrl);
      if (!['http:', 'https:'].includes(parsedImageUrl.protocol)) {
        throw new Error('URL invalide');
      }
    } catch {
      return res.status(400).json({
        success: false,
        message: 'L’URL de la photo est invalide.'
      });
    }
  }

  const files = Array.isArray(req.files) ? req.files : [];
  if (files.length === 0 && !imageUrl) {
    return res.status(400).json({
      success: false,
      message: 'Veuillez ajouter au moins une photo du logement.'
    });
  }

  try {
    const imageUrls = [];
    for (const file of files) {
      const url = await uploadImage(
        'property-images',
        req.ownerId,
        file.buffer,
        file.mimetype
      );
      imageUrls.push(url);
    }
    if (imageUrl) imageUrls.push(imageUrl);

    const { data, error } = await supabase
      .from('owner_properties')
      .insert({
        owner_id: req.ownerId,
        title,
        price,
        neighborhood,
        city,
        property_type: propertyType,
        description,
        listing_type: listingType,
        exact_address: exactAddress,
        latitude,
        longitude,
        image_url: imageUrls[0] || null,
        image_urls: imageUrls
      })
      .select(PROPERTY_FIELDS)
      .single();

    if (error) {
      console.error('Erreur création logement:', error);
      return res.status(500).json({
        success: false,
        message: 'Impossible d’enregistrer le logement.'
      });
    }

    return res.status(201).json({ success: true, property: data });
  } catch (err) {
    console.error('Erreur upload logement:', err);
    return res.status(500).json({
      success: false,
      message: err.message || 'Impossible d’enregistrer les photos.'
    });
  }
});

router.patch('/:id/archive', async (req, res) => {
  const isArchived = req.body?.isArchived;
  if (typeof isArchived !== 'boolean') {
    return res.status(400).json({
      success: false,
      message: 'Le statut d’archivage est invalide.'
    });
  }

  const { data, error } = await supabase
    .from('owner_properties')
    .update({ is_archived: isArchived, updated_at: new Date().toISOString() })
    .eq('id', req.params.id)
    .eq('owner_id', req.ownerId)
    .select(PROPERTY_FIELDS)
    .maybeSingle();

  if (error) {
    console.error('Erreur archivage logement:', error);
    return res.status(500).json({
      success: false,
      message: 'Impossible de modifier le statut du logement.'
    });
  }

  if (!data) {
    return res.status(404).json({
      success: false,
      message: 'Logement introuvable.'
    });
  }

  return res.json({ success: true, property: data });
});

export default router;
