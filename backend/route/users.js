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
