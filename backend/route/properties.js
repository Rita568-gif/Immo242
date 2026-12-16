import express from 'express';
import jwt from 'jsonwebtoken';
import { supabase } from '../db/supabase.js';

const router = express.Router();
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret) {
  throw new Error('JWT_SECRET est requis dans backend/.env');
}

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
    .select(
      'id, title, price, neighborhood, city, property_type, visit_count, image_url, is_archived'
    )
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

router.post('/', async (req, res) => {
  const title = String(req.body?.title || '').trim();
  const neighborhood = String(req.body?.neighborhood || '').trim();
  const city = String(req.body?.city || '').trim();
  const propertyType = String(req.body?.propertyType || '').trim();
  const imageUrl = String(req.body?.imageUrl || '').trim();
  const price = Number(req.body?.price);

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

  const { data, error } = await supabase
    .from('owner_properties')
    .insert({
      owner_id: req.ownerId,
      title,
      price,
      neighborhood,
      city,
      property_type: propertyType,
      image_url: imageUrl || null
    })
    .select(
      'id, title, price, neighborhood, city, property_type, visit_count, image_url, is_archived'
    )
    .single();

  if (error) {
    console.error('Erreur création logement:', error);
    return res.status(500).json({
      success: false,
      message: 'Impossible d’enregistrer le logement.'
    });
  }

  return res.status(201).json({ success: true, property: data });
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
    .select(
      'id, title, price, neighborhood, city, property_type, visit_count, image_url, is_archived'
    )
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
