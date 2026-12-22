import express from 'express';
import multer from 'multer';
import path from 'path';
import { supabase } from '../db/supabase.js';
import { requireAuth, requireAdmin } from '../middleware/auth.js';

const router = express.Router();

const BUCKET = 'certification-docs'; // bucket PRIVÉ : URLs signées uniquement
const MIME = { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp' };

const upload = multer({
  storage: multer.memoryStorage(),
  limits: { fileSize: 5 * 1024 * 1024, files: 2 }, // 5 Mo max par image
});

const toDto = (v) => ({
  id: v.id,
  status: v.status,
  rejectionReason: v.admin_note,
  createdAt: v.created_at,
});

// ---------- PROPRIÉTAIRE : envoyer les documents ----------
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

      // Vérification par extension (http envoie octet-stream depuis Flutter)
      const idExt = path.extname(idCard.originalname).toLowerCase();
      const proofExt = path.extname(proof.originalname).toLowerCase();
      if (!MIME[idExt] || !MIME[proofExt]) {
        return res.status(400).json({
          success: false,
          message: 'Formats acceptés : JPG, PNG ou WEBP.',
        });
      }

      const ownerId = req.user.id;

      const { data: existing } = await supabase
        .from('certification_requests')
        .select('id,status')
        .eq('owner_id', ownerId)
        .in('status', ['PENDING', 'APPROVED'])
        .maybeSingle();
      if (existing) {
        return res.status(409).json({
          success: false,
          message:
            existing.status === 'APPROVED'
              ? 'Votre compte est déjà certifié.'
              : 'Une demande est déjà en cours d’examen.',
        });
      }

      const stamp = Date.now();
      const idPath = `${ownerId}/${stamp}-id${idExt}`;
      const proofPath = `${ownerId}/${stamp}-proof${proofExt}`;

      const up1 = await supabase.storage
        .from(BUCKET)
        .upload(idPath, idCard.buffer, { contentType: MIME[idExt] });
      if (up1.error) throw up1.error;

      const up2 = await supabase.storage
        .from(BUCKET)
        .upload(proofPath, proof.buffer, { contentType: MIME[proofExt] });
      if (up2.error) throw up2.error;

      const { data, error } = await supabase
        .from('certification_requests')
        .insert({
          owner_id: ownerId,
          id_document_url: idPath,
          proof_of_residence_url: proofPath,
        })
        .select()
        .single();
      if (error) throw error;

      res.status(201).json({ success: true, verification: toDto(data) });
    } catch (err) {
      console.error(err);
      res.status(500).json({ success: false, message: 'Envoi impossible.' });
    }
  }
);

// ---------- PROPRIÉTAIRE : voir l’état de sa demande ----------
router.get('/verification/me', requireAuth, async (req, res) => {
  const { data, error } = await supabase
    .from('certification_requests')
    .select('*')
    .eq('owner_id', req.user.id)
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error) return res.status(500).json({ success: false, message: error.message });
  res.json({ success: true, verification: data ? toDto(data) : null });
});

// ---------- ADMIN : liste des demandes (avec liens temporaires 10 min) ----------
router.get('/admin/verifications', requireAuth, requireAdmin, async (req, res) => {
  const status = req.query.status || 'PENDING';
  const { data, error } = await supabase
    .from('certification_requests')
    .select('*')
    .eq('status', status)
    .order('created_at', { ascending: true });
  if (error) return res.status(500).json({ success: false, message: error.message });

  const ownerIds = [...new Set((data || []).map((item) => item.owner_id))];
  const { data: owners, error: ownersError } = ownerIds.length
    ? await supabase.from('users').select('id, full_name, phone_number').in('id', ownerIds)
    : { data: [], error: null };
  if (ownersError) return res.status(500).json({ success: false, message: ownersError.message });
  const ownerById = new Map((owners || []).map((owner) => [String(owner.id), owner]));

  const items = [];
  for (const v of data || []) {
    const [idUrl, proofUrl] = await Promise.all([
      supabase.storage.from(BUCKET).createSignedUrl(v.id_document_url, 600),
      supabase.storage.from(BUCKET).createSignedUrl(v.proof_of_residence_url, 600),
    ]);
    if (idUrl.error || proofUrl.error) {
      console.error('GET /admin/verifications signed URLs', idUrl.error || proofUrl.error);
      return res.status(500).json({
        success: false,
        message: 'Impossible de générer les liens sécurisés des documents.',
      });
    }

    const owner = ownerById.get(String(v.owner_id));
    items.push({
      ...toDto(v),
      ownerName: owner?.full_name,
      ownerPhone: owner?.phone_number,
      idCardUrl: idUrl.data.signedUrl,
      proofUrl: proofUrl.data.signedUrl,
    });
  }
  res.json({ success: true, verifications: items });
});

// ---------- ADMIN : approuver / refuser ----------
router.patch('/admin/verifications/:id', requireAuth, requireAdmin, async (req, res) => {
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
      updated_at: new Date().toISOString(),
    })
    .eq('id', req.params.id)
    .eq('status', 'PENDING')
    .select()
    .maybeSingle();

  if (error) return res.status(500).json({ success: false, message: error.message });
  if (!data) return res.status(404).json({ success: false, message: 'Demande introuvable ou déjà traitée.' });

  // Met à jour le badge de vérification du propriétaire
  const { error: ownerUpdateError } = await supabase
    .from('users')
    .update({ is_identity_verified: status === 'APPROVED' })
    .eq('id', data.owner_id);
  if (ownerUpdateError) {
    console.error('PATCH /admin/verifications owner status', ownerUpdateError);
    return res.status(500).json({
      success: false,
      message: 'La décision est enregistrée, mais le statut du profil propriétaire n’a pas été mis à jour.',
    });
  }

  // Notification au propriétaire (non bloquant si la table n’existe pas)
  try {
    const message = status === 'APPROVED'
      ? 'Félicitations ! Votre compte propriétaire a été certifié par l’administration Immo242.'
      : `Votre demande de certification a été refusée. Motif : ${reason.trim()}. Vous pouvez soumettre une nouvelle demande.`;
    const { error: notificationError } = await supabase.from('notifications').insert({
      user_id: String(data.owner_id),
      type: 'CERTIFICATION',
      message,
      is_read: false,
    });
    if (notificationError) throw notificationError;
  } catch (notifErr) {
    console.warn('Notification non envoyée:', notifErr.message);
  }

  res.json({ success: true, verification: toDto(data) });
});

export default router;
