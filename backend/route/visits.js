import express from 'express';
import { supabase } from '../db/supabase.js';
import { requireAuth, requireOwner } from '../middleware/auth.js';

const router = express.Router();

// Toutes les routes visites sont réservées aux propriétaires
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

  const [{ data: properties }, { data: tenants }] = await Promise.all([
    propertyIds.length
      ? supabase.from('properties').select('id, title').in('id', propertyIds)
      : { data: [] },
    tenantIds.length
      ? supabase.from('users').select('id, full_name').in('id', tenantIds)
      : { data: [] },
  ]);

  const propertyMap = new Map((properties || []).map((p) => [p.id, p.title]));
  const tenantMap = new Map((tenants || []).map((u) => [String(u.id), u.full_name]));

  const result = list.map((v) => ({
    id: v.id,
    propertyId: v.property_id,
    propertyTitle: propertyMap.get(v.property_id) ?? 'Bien supprimé',
    tenantId: v.tenant_id,
    tenantName: tenantMap.get(String(v.tenant_id)) ?? 'Visiteur',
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
