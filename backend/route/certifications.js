import express from 'express';
import multer from 'multer';
import { supabase } from '../db/supabase.js';
import { uploadFile, createSignedUrl, isAllowedImage } from '../lib/storage.js';
import { verifyToken, requireRole } from '../middleware/auth.js';

const router = express.Router();

const uploadDocs = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 8 * 1024 * 1024 }, // 8 Mo par document
  fileFilter: (req, file, cb) => {
    if (isAllowedImage(file.mimetype)) {
      cb(null, true);
    } else {
      const error = new Error('Format non supporté (JPEG, PNG, WebP, GIF).');
      error.statusCode = 400;
      cb(error);
    }
  },
});

const DOCS_BUCKET = 'certification-docs';

const REQUEST_FIELDS =
  'id, owner_id, id_document_url, proof_of_residence_url, status, admin_note, created_at, reviewed_at';

// Champs exposés au propriétaire : jamais les URLs des documents privés
const OWNER_REQUEST_FIELDS =
  'id, status, admin_note, created_at, reviewed_at';

// POST /certifications — demande de certification (propriétaire)
router.post(
  '/',
  verifyToken,
  requireRole('LANDLORD'),
  uploadDocs.fields([
    { name: 'idDocument', maxCount: 1 },
    { name: 'proofOfResidence', maxCount: 1 },
  ]),
  async (req, res) => {
    const idDocument = req.files?.idDocument?.[0];
    const proofOfResidence = req.files?.proofOfResidence?.[0];

    if (!idDocument || !proofOfResidence) {
      return res.status(400).json({
        success: false,
        message: 'La pièce d’identité et le justificatif de résidence sont requis.'
      });
    }

    const ownerId = String(req.user.userId);

    // Une seule demande en attente à la fois
    const { data: pending } = await supabase
      .from('certification_requests')
      .select('id')
      .eq('owner_id', ownerId)
      .eq('status', 'PENDING')
      .maybeSingle();

    if (pending) {
      return res.status(409).json({
        success: false,
        message: 'Une demande de certification est déjà en cours d’examen.'
      });
    }

    try {
      // Bucket privé : on stocke le chemin de l'objet, pas une URL publique
      const [idDocumentPath, proofPath] = await Promise.all([
        uploadFile(DOCS_BUCKET, ownerId, idDocument.buffer, idDocument.mimetype),
        uploadFile(DOCS_BUCKET, ownerId, proofOfResidence.buffer, proofOfResidence.mimetype),
      ]);

      const { data, error } = await supabase
        .from('certification_requests')
        .insert({
          owner_id: ownerId,
          id_document_url: idDocumentPath,
          proof_of_residence_url: proofPath,
          status: 'PENDING',
        })
        .select(OWNER_REQUEST_FIELDS)
        .single();

      if (error) {
        console.error('Erreur création certification:', error);
        return res.status(500).json({
          success: false,
          message: 'Impossible d’envoyer la demande de certification.'
        });
      }

      return res.status(201).json({ success: true, request: data });
    } catch (err) {
      console.error('Erreur upload certification:', err);
      return res.status(500).json({
        success: false,
        message: err.message || 'Impossible d’envoyer les documents.'
      });
    }
  }
);

// GET /certifications/me — dernières demandes du propriétaire connecté
router.get('/me', verifyToken, requireRole('LANDLORD'), async (req, res) => {
  const { data, error } = await supabase
    .from('certification_requests')
    .select(OWNER_REQUEST_FIELDS)
    .eq('owner_id', String(req.user.userId))
    .order('created_at', { ascending: false })
    .limit(10);

  if (error) {
    console.error('Erreur lecture certifications:', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les demandes.' });
  }

  return res.json({ success: true, requests: data || [] });
});

// ===== ROUTES ADMIN =====

// GET /certifications/admin — liste des demandes (filtres : status=)
router.get('/admin', verifyToken, requireRole('ADMIN'), async (req, res) => {
  const status = String(req.query.status || '').trim().toUpperCase();

  let query = supabase
    .from('certification_requests')
    .select(REQUEST_FIELDS)
    .order('created_at', { ascending: false })
    .limit(100);

  if (['PENDING', 'APPROVED', 'REJECTED'].includes(status)) {
    query = query.eq('status', status);
  }

  const { data, error } = await query;
  if (error) {
    console.error('Erreur liste certifications admin:', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les demandes.' });
  }

  // Jointure manuelle avec la table users pour le nom/téléphone du propriétaire
  const ownerIds = [...new Set((data || []).map((r) => r.owner_id))];
  const { data: owners } = ownerIds.length
    ? await supabase
        .from('users')
        .select('id, full_name, email, phone_number, is_identity_verified')
        .in('id', ownerIds)
    : { data: [] };

  const ownerMap = new Map((owners || []).map((u) => [String(u.id), u]));
  const requests = (data || []).map((r) => ({
    ...r,
    owner: ownerMap.get(String(r.owner_id)) || null,
  }));

  // Bucket privé : on remplace les chemins stockés par des URLs signées
  // valables 1h, accessibles uniquement à l'admin authentifié.
  await Promise.all(
    requests.map(async (r) => {
      for (const field of ['id_document_url', 'proof_of_residence_url']) {
        const value = r[field];
        if (typeof value === 'string' && value && !value.startsWith('http')) {
          r[field] = await createSignedUrl(DOCS_BUCKET, value);
        }
      }
    })
  );

  return res.json({ success: true, requests });
});

// PATCH /certifications/admin/:id — approuver ou refuser
router.patch('/admin/:id', verifyToken, requireRole('ADMIN'), async (req, res) => {
  const decision = String(req.body?.decision || '').trim().toUpperCase();
  if (!['APPROVED', 'REJECTED'].includes(decision)) {
    return res.status(400).json({
      success: false,
      message: 'Décision invalide (APPROVED ou REJECTED).'
    });
  }

  const adminNote = req.body?.note ? String(req.body.note).trim().slice(0, 500) : null;

  const { data: request, error: fetchError } = await supabase
    .from('certification_requests')
    .select(REQUEST_FIELDS)
    .eq('id', req.params.id)
    .maybeSingle();

  if (fetchError || !request) {
    return res.status(404).json({ success: false, message: 'Demande introuvable.' });
  }

  if (request.status !== 'PENDING') {
    return res.status(409).json({
      success: false,
      message: 'Cette demande a déjà été traitée.'
    });
  }

  const now = new Date().toISOString();

  const { data: updated, error: updateError } = await supabase
    .from('certification_requests')
    .update({
      status: decision,
      admin_note: adminNote,
      reviewed_at: now,
      reviewed_by: String(req.user.userId),
    })
    .eq('id', request.id)
    .select(REQUEST_FIELDS)
    .single();

  if (updateError) {
    console.error('Erreur mise à jour certification:', updateError);
    return res.status(500).json({ success: false, message: 'Impossible de traiter la demande.' });
  }

  // Met à jour le statut de vérification du propriétaire
  await supabase
    .from('users')
    .update({ is_identity_verified: decision === 'APPROVED' })
    .eq('id', request.owner_id);

  // Notification au propriétaire
  const message = decision === 'APPROVED'
    ? 'Félicitations ! Votre compte propriétaire a été certifié par l’administration Immo242.'
    : `Votre demande de certification a été refusée.${adminNote ? ` Motif : ${adminNote}` : ''} Vous pouvez soumettre une nouvelle demande.`;

  await supabase.from('notifications').insert({
    user_id: String(request.owner_id),
    type: 'CERTIFICATION',
    message,
    is_read: false,
  });

  return res.json({ success: true, request: updated });
});

export default router;
