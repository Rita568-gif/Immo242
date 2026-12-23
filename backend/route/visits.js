import express from 'express';
import { randomInt, randomUUID } from 'node:crypto';
import { supabase } from '../db/supabase.js';
import { requireAuth, requireOwner } from '../middleware/auth.js';

const router = express.Router();

// MVP : le paiement est simulé, mais le PIN et la visite sont persistés côté serveur.
router.post('/unlock', async (req, res) => {
  const propertyId = String(req.body?.property_id || '').trim();
  const phone = String(req.body?.phone_number || '').replace(/\s+/g, '');
  if (!propertyId || !/^\+242(04|05|06)\d{7}$/.test(phone)) {
    return res.status(400).json({
      success: false,
      message: 'Annonce et numéro valide (+24204/05/06 suivi de 7 chiffres) requis.',
    });
  }

  const { data: property, error: propertyError } = await supabase
    .from('owner_properties')
    .select('id, owner_id')
    .eq('id', propertyId)
    .eq('is_archived', false)
    .maybeSingle();
  if (propertyError) {
    console.error('POST /visits/unlock property', propertyError);
    return res.status(500).json({
      success: false,
      message: 'Impossible de vérifier cette annonce.',
    });
  }
  if (!property) {
    return res.status(404).json({
      success: false,
      message: 'Annonce introuvable ou indisponible.',
    });
  }

  const expiresAt = new Date(Date.now() + 72 * 60 * 60 * 1000);
  const pinCode = String(randomInt(1000, 10000));
  const { data: visit, error } = await supabase
    .from('visits')
    .insert({
      property_id: property.id,
      owner_id: property.owner_id,
      tenant_id: randomUUID(),
      tenant_phone: phone,
      visit_status: 'UNLOCKED',
      pin_code: pinCode,
      pin_expires_at: expiresAt.toISOString(),
    })
    .select('id')
    .single();
  if (error) {
    console.error('POST /visits/unlock', error);
    const message = error.code === '23503'
      ? 'Une ancienne relation bloque la visite. Exécutez backend/db/visits.sql dans Supabase.'
      : ['23502', '23514', '42703', 'PGRST204', 'PGRST205'].includes(error.code)
        ? 'La base des visites doit être mise à jour. Exécutez backend/db/visits.sql dans Supabase.'
        : error.code === '42501'
          ? 'Le backend n’a pas les droits requis sur visits. Vérifiez la clé service_role et les droits Supabase.'
          : `Impossible de créer la visite (code ${error.code || 'inconnu'}).`;
    return res.status(500).json({
      success: false,
      message,
      code: error.code || null,
    });
  }

  return res.status(201).json({
    success: true,
    visit: {
      id: visit.id,
      pinCode,
      pinExpiresAt: expiresAt.toISOString(),
    },
  });
});

// Toutes les autres routes visites sont réservées aux propriétaires
router.use(requireAuth, requireOwner);

// GET /visits/owner — visites des biens du propriétaire connecté
router.get('/owner', async (req, res) => {
  const { data: visits, error } = await supabase
    .from('visits')
    .select('*')
    .eq('owner_id', req.user.id)
    .order('created_at', { ascending: false });

  if (error) {
    console.error('GET /visits/owner', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les visites.' });
  }

  const list = visits || [];
  const propertyIds = [...new Set(list.map((v) => v.property_id).filter(Boolean))];
  const tenantIds = [...new Set(list.map((v) => v.tenant_id).filter(Boolean))];

  const [{ data: properties }, { data: legacyProperties }, { data: tenants }] = await Promise.all([
    propertyIds.length
      ? supabase.from('owner_properties').select('id, title').in('id', propertyIds)
      : { data: [] },
    propertyIds.length
      ? supabase.from('properties').select('id, title').in('id', propertyIds)
      : { data: [] },
    tenantIds.length
      ? supabase.from('users').select('id, full_name').in('id', tenantIds)
      : { data: [] },
  ]);

  const propertyMap = new Map((properties || []).map((p) => [p.id, p.title]));
  for (const property of legacyProperties || []) {
    if (!propertyMap.has(property.id)) propertyMap.set(property.id, property.title);
  }
  const tenantMap = new Map((tenants || []).map((u) => [String(u.id), u.full_name]));

  const result = list.map((v) => ({
    id: v.id,
    propertyId: v.property_id,
    propertyTitle: propertyMap.get(v.property_id) ?? 'Bien supprimé',
    tenantId: v.tenant_id,
    tenantName: tenantMap.get(String(v.tenant_id)) ?? v.tenant_phone ?? 'Visiteur',
    visitStatus: v.visit_status,
    status: v.visit_status,
    pinExpiresAt: v.pin_expires_at,
    ownerRating: v.owner_rating,
    createdAt: v.created_at,
  }));

  return res.json({ success: true, visits: result });
});

// POST /visits/validate-pin — le propriétaire valide le PIN du visiteur sur place
router.post('/validate-pin', async (req, res) => {
  const propertyId = String(req.body?.property_id || '').trim();
  const pinCode = String(req.body?.pin_code || '').trim();

  if (!propertyId || !/^\d{4}$/.test(pinCode)) {
    return res.status(400).json({
      success: false,
      message: 'Bien visité et code PIN à 4 chiffres requis.',
    });
  }

  // Visite éligible : déblocée, PIN correct, non expiré, sur un bien du propriétaire
  const { data: visit, error: findError } = await supabase
    .from('visits')
    .select('id')
    .eq('property_id', propertyId)
    .eq('owner_id', req.user.id)
    .eq('pin_code', pinCode)
    .eq('visit_status', 'UNLOCKED')
    .gt('pin_expires_at', new Date().toISOString())
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();

  if (findError) {
    console.error('POST /visits/validate-pin', findError);
    return res.status(500).json({ success: false, message: 'Vérification impossible.' });
  }

  if (!visit) {
    return res.status(401).json({
      success: false,
      message: 'Code PIN incorrect ou expiré.',
    });
  }

  const { error: updateError } = await supabase
    .from('visits')
    .update({
      visit_status: 'IN_PROGRESS',
      validated_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    })
    .eq('id', visit.id);

  if (updateError) {
    console.error('MAJ visite IN_PROGRESS', updateError);
    return res.status(500).json({ success: false, message: 'Validation impossible.' });
  }

  // Nombre de visites en cours du propriétaire (pour le message de confirmation)
  const { count } = await supabase
    .from('visits')
    .select('id', { count: 'exact', head: true })
    .eq('owner_id', req.user.id)
    .eq('visit_status', 'IN_PROGRESS');

  return res.json({
    success: true,
    visit_id: visit.id,
    updated_visit_count: count ?? undefined,
  });
});

// PATCH /visits/:id/complete — le propriétaire clôt la visite
router.patch('/:id/complete', async (req, res) => {
  const { data, error } = await supabase
    .from('visits')
    .update({
      visit_status: 'COMPLETED',
      completed_at: new Date().toISOString(),
      updated_at: new Date().toISOString(),
    })
    .eq('id', req.params.id)
    .eq('owner_id', req.user.id)
    .eq('visit_status', 'IN_PROGRESS')
    .select('id')
    .maybeSingle();

  if (error) {
    console.error('PATCH /visits/:id/complete', error);
    return res.status(500).json({ success: false, message: 'Impossible de terminer la visite.' });
  }
  if (!data) {
    return res.status(404).json({ success: false, message: 'Visite introuvable ou non en cours.' });
  }
  return res.json({ success: true });
});

// POST /visits/:id/rating — le propriétaire note le visiteur (1 à 5)
router.post('/:id/rating', async (req, res) => {
  const score = Number(req.body?.score);
  if (!Number.isInteger(score) || score < 1 || score > 5) {
    return res.status(400).json({ success: false, message: 'Note invalide (1 à 5).' });
  }

  const { data, error } = await supabase
    .from('visits')
    .update({ owner_rating: score, updated_at: new Date().toISOString() })
    .eq('id', req.params.id)
    .eq('owner_id', req.user.id)
    .select('id')
    .maybeSingle();

  if (error) {
    console.error('POST /visits/:id/rating', error);
    return res.status(500).json({ success: false, message: 'Impossible d’enregistrer la note.' });
  }
  if (!data) {
    return res.status(404).json({ success: false, message: 'Visite introuvable.' });
  }
  return res.json({ success: true });
});

export default router;
