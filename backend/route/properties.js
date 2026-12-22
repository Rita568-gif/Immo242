// routes/owner.js  — annonces (owner_properties) + certification (certification_requests)
//
// ⚠️ IMPORTANT : l'erreur "tous les champs obligatoires doivent être remplis" vient de
// l'ANCIENNE route POST /properties de ton backend. Cherche cette phrase dans le dossier du
// backend, puis supprime ou commente cette ancienne route : si elle est déclarée avant
// celle-ci dans app.js, c'est elle qui répond et ce fichier n'est jamais appelé.
//
// Adapte aussi requireAuth / requireAdmin à ton middleware (req.user = { id, role }).
export default router;
const express = require('express');
const multer = require('multer');
const path = require('path');
const { createClient } = require('@supabase/supabase-js');

const router = express.Router();
const { requireAuth, requireAdmin } = require('../middleware/auth');

const supabase = createClient(
  process.env.SUPABASE_URL,
  process.env.SUPABASE_SERVICE_ROLE_KEY
);

const MIME = { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp' };
const TYPES = ['APARTMENT', 'HOUSE', 'STUDIO', 'LAND', 'COMMERCIAL'];
const LISTINGS = ['RENT', 'SALE'];
const STATUSES = ['AVAILABLE', 'RENTED', 'ARCHIVED'];

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024, files: 5 },
});

const extOf = (f) => path.extname(f.originalname).toLowerCase();

// =====================================================
// ANNONCES  (table owner_properties)
// =====================================================

// Format lu par Property.fromJson côté Flutter -> à réutiliser dans ton GET /properties
const toDto = (p) => ({
  id: p.id,
  title: p.title,
  description: p.description,
  price: Number(p.price),
  neighborhood: p.neighborhood,
  city: p.city,
  propertyType: p.property_type,
  listingType: p.listing_type || 'RENT',
  status: p.is_archived ? 'ARCHIVED' : p.status || 'AVAILABLE',
  isArchived: !!p.is_archived,
  visitCount: p.visit_count ?? 0,
  imageUrl: p.image_url || (Array.isArray(p.image_urls) && p.image_urls[0]) || '',
  imageUrls: Array.isArray(p.image_urls) ? p.image_urls : [],
});

router.post('/properties', requireAuth, upload.array('images', 5), async (req, res) => {
  try {
    const b = req.body;
    const price = Number(b.price);

    // Message précis : on voit exactement quel champ pose problème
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
    for (const f of req.files) {
      if (!MIME[extOf(f)]) {
        return res.status(400).json({ success: false, message: 'Photos acceptées : JPG, PNG, WEBP.' });
      }
    }

    // Upload des photos -> URLs publiques
    const stamp = Date.now();
    const urls = [];
    for (let i = 0; i < req.files.length; i++) {
      const f = req.files[i];
      const p = `${req.user.id}/${stamp}-${i}${extOf(f)}`;
      const up = await supabase.storage.from('property-photos').upload(p, f.buffer, {
        contentType: MIME[extOf(f)],
      });
      if (up.error) throw up.error;
      urls.push(supabase.storage.from('property-photos').getPublicUrl(p).data.publicUrl);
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
        listing_type: LISTINGS.includes(b.listingType) ? b.listingType : 'RENT',
        exact_address: b.exactAddress.trim(),
        latitude: Number.isNaN(lat) ? null : lat,
        longitude: Number.isNaN(lng) ? null : lng,
        image_url: urls[0],
        image_urls: urls,
        status: 'AVAILABLE',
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

router.patch('/properties/:id/status', requireAuth, express.json(), async (req, res) => {
  const { status } = req.body;
  if (!STATUSES.includes(status)) {
    return res.status(400).json({ success: false, message: 'Statut invalide.' });
  }
  const { data, error } = await supabase
    .from('owner_properties')
    .update({
      status,
      is_archived: status === 'ARCHIVED', // garde l'ancien champ synchronisé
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

// =====================================================
// CERTIFICATION  (table certification_requests)
// =====================================================
const DOCS = 'owner-documents'; // bucket privé
const certDto = (c) => ({
  id: c.id,
  status: String(c.status || '').toUpperCase(),
  rejectionReason: c.admin_note,
  createdAt: c.created_at,
});

router.post(
  '/verification',
  requireAuth,
  upload.fields([
    { name: 'idCard', maxCount: 1 },
    { name: 'proofOfResidence', maxCount: 1 },
  ]),
  async (req, res) => {
    try {
      const idCard = req.files?.idCard?.[0];
      const proof = req.files?.proofOfResidence?.[0];
      if (!idCard || !proof) {
        return res.status(400).json({
          success: false,
          message: 'La carte d’identité et la preuve de logement sont obligatoires.',
        });
      }
      if (!MIME[extOf(idCard)] || !MIME[extOf(proof)]) {
        return res.status(400).json({ success: false, message: 'Formats acceptés : JPG, PNG, WEBP.' });
      }

      const { data: existing } = await supabase
        .from('certification_requests')
        .select('id,status')
        .eq('owner_id', req.user.id)
        .in('status', ['PENDING', 'APPROVED'])
        .limit(1)
        .maybeSingle();
      if (existing) {
        return res.status(409).json({
          success: false,
          message:
            String(existing.status).toUpperCase() === 'APPROVED'
              ? 'Votre compte est déjà certifié.'
              : 'Une demande est déjà en cours d’examen.',
        });
      }

      const stamp = Date.now();
      const idPath = `${req.user.id}/${stamp}-id${extOf(idCard)}`;
      const proofPath = `${req.user.id}/${stamp}-proof${extOf(proof)}`;
      for (const [p, f] of [[idPath, idCard], [proofPath, proof]]) {
        const up = await supabase.storage.from(DOCS).upload(p, f.buffer, { contentType: MIME[extOf(f)] });
        if (up.error) throw up.error;
      }

      // On stocke le CHEMIN dans les colonnes *_url ; l'admin reçoit des liens temporaires
      const { data, error } = await supabase
        .from('certification_requests')
        .insert({
          owner_id: req.user.id,
          id_document_url: idPath,
          proof_of_residence_url: proofPath,
          status: 'PENDING',
        })
        .select()
        .single();
      if (error) throw error;

      res.status(201).json({ success: true, verification: certDto(data) });
    } catch (err) {
      console.error('POST /verification', err);
      res.status(500).json({ success: false, message: err.message || 'Envoi impossible.' });
    }
  }
);

router.get('/verification/me', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('certification_requests')
    .select('*')
    .eq('owner_id', req.user.id)
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) return res.status(500).json({ success: false, message: error.message });
  res.json({ success: true, verification: data ? certDto(data) : null });
});

// ----- ADMIN : demandes + liens temporaires (10 min) -----
router.get('/admin/verifications', requireAuth, requireAdmin, async (req, res) => {
  const status = String(req.query.status || 'PENDING').toUpperCase();
  const { data, error } = await supabase
    .from('certification_requests')
    .select('*')
    .eq('status', status)
    .order('created_at', { ascending: true });
  if (error) return res.status(500).json({ success: false, message: error.message });

  const ids = [...new Set(data.map((c) => c.owner_id))];
  const { data: owners } = ids.length
    ? await supabase.from('users').select('id, full_name, phone_number').in('id', ids)
    : { data: [] };
  const byId = Object.fromEntries((owners || []).map((u) => [u.id, u]));

  const items = await Promise.all(
    data.map(async (c) => {
      const [a, b] = await Promise.all([
        supabase.storage.from(DOCS).createSignedUrl(c.id_document_url, 600),
        supabase.storage.from(DOCS).createSignedUrl(c.proof_of_residence_url, 600),
      ]);
      return {
        ...certDto(c),
        ownerName: byId[c.owner_id]?.full_name,
        ownerPhone: byId[c.owner_id]?.phone_number,
        idCardUrl: a.data?.signedUrl,
        proofUrl: b.data?.signedUrl,
      };
    })
  );
  res.json({ success: true, verifications: items });
});

router.patch('/admin/verifications/:id', requireAuth, requireAdmin, express.json(), async (req, res) => {
  const { status, reason } = req.body;
  if (!['APPROVED', 'REJECTED'].includes(status)) {
    return res.status(400).json({ success: false, message: 'Statut invalide.' });
  }
  if (status === 'REJECTED' && !reason?.trim()) {
    return res.status(400).json({ success: false, message: 'Indiquez le motif du refus.' });
  }
  const { data, error } = await supabase
    .from('certification_requests')
    .update({
      status,
      admin_note: status === 'REJECTED' ? reason.trim() : null,
      reviewed_by: req.user.id,
      reviewed_at: new Date().toISOString(),
    })
    .eq('id', req.params.id)
    .eq('status', 'PENDING')
    .select()
    .maybeSingle();
  if (error) return res.status(500).json({ success: false, message: error.message });
  if (!data) return res.status(404).json({ success: false, message: 'Demande introuvable ou déjà traitée.' });
  res.json({ success: true, verification: certDto(data) });
});

module.exports = router;
// Dans app.js :  app.use('/', require('./routes/owner'));