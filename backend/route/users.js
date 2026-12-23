import express from 'express';
import { supabase } from '../db/supabase.js';
import { requireAuth, requireAdmin } from '../middleware/auth.js';

const router = express.Router();
const USER_ROLES = ['TENANT', 'LANDLORD', 'ADMIN'];

function publicUser(user) {
  if (!user) return user;
  const { password_hash: _passwordHash, ...safeUser } = user;
  return safeUser;
}

function adminProperty(property, owner) {
  const photos = Array.isArray(property.image_urls) && property.image_urls.length
    ? property.image_urls
    : property.image_url
      ? [property.image_url]
      : [];

  return {
    id: property.id,
    landlord_id: property.owner_id,
    title: property.title,
    description: property.description,
    type: property.property_type,
    status: property.is_archived ? 'ARCHIVED' : 'AVAILABLE',
    price_xaf: Number(property.price),
    neighborhood: property.neighborhood,
    city: property.city,
    photos_public: photos,
    created_at: property.created_at,
    landlord_name: owner?.full_name ?? null,
    landlord_verified: owner?.is_identity_verified ?? false,
  };
}

router.get('/admin/users', requireAuth, requireAdmin, async (req, res) => {
  const role = String(req.query.role || 'ALL');
  if (role !== 'ALL' && !USER_ROLES.includes(role)) {
    return res.status(400).json({ success: false, message: 'Filtre de rôle invalide.' });
  }

  let query = supabase
    .from('users')
    .select('id, phone_number, full_name, email, role, is_identity_verified, created_at')
    .order('created_at', { ascending: false });
  if (role !== 'ALL') query = query.eq('role', role);

  const { data, error } = await query;
  if (error) {
    console.error('GET /admin/users', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les utilisateurs.' });
  }

  return res.json({ success: true, users: data || [] });
});

router.patch('/admin/users/:id/verification', requireAuth, requireAdmin, async (req, res) => {
  if (typeof req.body?.verified !== 'boolean') {
    return res.status(400).json({ success: false, message: 'Statut de vérification invalide.' });
  }

  const { data, error } = await supabase
    .from('users')
    .update({ is_identity_verified: req.body.verified })
    .eq('id', req.params.id)
    .eq('role', 'LANDLORD')
    .select('id, phone_number, full_name, email, role, is_identity_verified, created_at')
    .maybeSingle();

  if (error) {
    console.error('PATCH /admin/users/:id/verification', error);
    return res.status(500).json({ success: false, message: 'Impossible de modifier la vérification.' });
  }
  if (!data) return res.status(404).json({ success: false, message: 'Propriétaire introuvable.' });

  return res.json({ success: true, user: data });
});

router.patch('/admin/users/:id/role', requireAuth, requireAdmin, async (req, res) => {
  const role = String(req.body?.role || '');
  if (!USER_ROLES.includes(role)) {
    return res.status(400).json({ success: false, message: 'Rôle invalide.' });
  }

  const { data, error } = await supabase
    .from('users')
    .update({ role })
    .eq('id', req.params.id)
    .select('id, phone_number, full_name, email, role, is_identity_verified, created_at')
    .maybeSingle();

  if (error) {
    console.error('PATCH /admin/users/:id/role', error);
    return res.status(500).json({ success: false, message: 'Impossible de modifier le rôle.' });
  }
  if (!data) return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });

  return res.json({ success: true, user: data });
});

router.delete('/admin/users/:id', requireAuth, requireAdmin, async (req, res) => {
  if (String(req.user.id) === req.params.id) {
    return res.status(400).json({ success: false, message: 'Vous ne pouvez pas supprimer votre propre compte.' });
  }

  const { data, error } = await supabase
    .from('users')
    .delete()
    .eq('id', req.params.id)
    .select('id')
    .maybeSingle();

  if (error) {
    console.error('DELETE /admin/users/:id', error);
    return res.status(409).json({ success: false, message: 'Impossible de supprimer cet utilisateur et ses données liées.' });
  }
  if (!data) return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });

  return res.json({ success: true });
});

// GET /admin/stats — compteurs du dashboard admin
router.get('/admin/stats', requireAuth, requireAdmin, async (req, res) => {
  const count = async (table, build) => {
    let q = supabase.from(table).select('id', { count: 'exact', head: true });
    if (build) q = build(q);
    const { count: n, error } = await q;
    if (error) throw error;
    return n ?? 0;
  };

  try {
    const [totalUsers, totalProperties, totalVisits, verifiedLandlords] =
      await Promise.all([
        count('users'),
        count('owner_properties'),
        count('visits'),
        count('users', (q) =>
          q.eq('role', 'LANDLORD').eq('is_identity_verified', true)),
      ]);
    return res.json({
      success: true,
      stats: {
        total_users: totalUsers,
        total_properties: totalProperties,
        total_unlocks: totalVisits,
        verified_landlords: verifiedLandlords,
      },
    });
  } catch (error) {
    console.error('GET /admin/stats', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les statistiques.' });
  }
});

router.get('/admin/properties', requireAuth, requireAdmin, async (req, res) => {
  const status = String(req.query.status || 'ALL');
  if (!['ALL', 'AVAILABLE', 'ARCHIVED', 'RENTED'].includes(status)) {
    return res.status(400).json({ success: false, message: 'Filtre invalide.' });
  }
  if (status === 'RENTED') {
    return res.json({ success: true, properties: [] });
  }

  let query = supabase
    .from('owner_properties')
    .select(
      'id, owner_id, title, description, property_type, price, neighborhood, city, image_url, image_urls, is_archived, created_at',
    )
    .order('created_at', { ascending: false });
  if (status === 'AVAILABLE') query = query.eq('is_archived', false);
  if (status === 'ARCHIVED') query = query.eq('is_archived', true);

  const { data: properties, error } = await query;
  if (error) {
    console.error('GET /admin/properties', error);
    return res.status(500).json({
      success: false,
      message: 'Impossible de charger les annonces.',
    });
  }

  const ownerIds = [...new Set((properties || []).map((property) => property.owner_id))];
  const { data: owners, error: ownersError } = ownerIds.length
    ? await supabase
        .from('users')
        .select('id, full_name, is_identity_verified')
        .in('id', ownerIds)
    : { data: [], error: null };
  if (ownersError) {
    console.error('GET /admin/properties owners', ownersError);
    return res.status(500).json({
      success: false,
      message: 'Impossible de charger les propriétaires des annonces.',
    });
  }

  const ownersById = new Map(
    (owners || []).map((owner) => [String(owner.id), owner]),
  );
  return res.json({
    success: true,
    properties: (properties || []).map((property) =>
      adminProperty(property, ownersById.get(String(property.owner_id))),
    ),
  });
});

router.patch(
  '/admin/properties/:id/status',
  requireAuth,
  requireAdmin,
  async (req, res) => {
    const status = String(req.body?.status || '');
    if (!['AVAILABLE', 'ARCHIVED'].includes(status)) {
      return res.status(400).json({ success: false, message: 'Statut invalide.' });
    }

    const { data, error } = await supabase
      .from('owner_properties')
      .update({
        is_archived: status === 'ARCHIVED',
        updated_at: new Date().toISOString(),
      })
      .eq('id', req.params.id)
      .select('id')
      .maybeSingle();
    if (error) {
      console.error('PATCH /admin/properties/:id/status', error);
      return res.status(500).json({
        success: false,
        message: 'Impossible de modifier le statut de l’annonce.',
      });
    }
    if (!data) {
      return res.status(404).json({ success: false, message: 'Annonce introuvable.' });
    }
    return res.json({ success: true });
  },
);

router.delete('/admin/properties/:id', requireAuth, requireAdmin, async (req, res) => {
  const { data, error } = await supabase
    .from('owner_properties')
    .delete()
    .eq('id', req.params.id)
    .select('id')
    .maybeSingle();
  if (error) {
    console.error('DELETE /admin/properties/:id', error);
    return res.status(409).json({
      success: false,
      message: 'Impossible de supprimer cette annonce.',
    });
  }
  if (!data) return res.status(404).json({ success: false, message: 'Annonce introuvable.' });
  return res.json({ success: true });
});

// GET /users/me — profil de l'utilisateur connecté
router.get('/me', requireAuth, async (req, res) => {
  const { data: user, error } = await supabase
    .from('users')
    .select('*')
    .eq('id', req.user.id)
    .maybeSingle();

  if (error || !user) {
    return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });
  }

  return res.json({ success: true, user: publicUser(user) });
});

export default router;
