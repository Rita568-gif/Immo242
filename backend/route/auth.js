import express from 'express';
import jwt from 'jsonwebtoken';
import { supabase } from '../db/supabase.js';

const router = express.Router();

// Stockage temporaire en mémoire pour le MVP (OTP valide 5 min)
const otpStore = new Map();

function normalizeCongoPhone(phone) {
  const cleaned = String(phone || '').replace(/\s+/g, '');
  if (/^\+242(04|05|06)\d{7}$/.test(cleaned)) {
    return cleaned;
  }
  return null;
}

// POST /auth/otp
router.post('/otp', (req, res) => {
  const phone = normalizeCongoPhone(req.body?.phone_number);
  if (!phone) {
    return res.status(400).json({
      success: false,
      message: 'Numéro invalide. Utilisez le format +24206..., +24205... ou +24204...'
    });
  }

  // Code fixe "123456" pour les tests MVP
  const code = '123456';
  otpStore.set(phone, {
    code,
    expiresAt: Date.now() + 5 * 60 * 1000
  });

  return res.json({
    success: true,
    message: `Code OTP envoyé au ${phone} (code test MVP : ${code})`
  });
});

// POST /auth/verify
router.post('/verify', async (req, res) => {
  const phone = normalizeCongoPhone(req.body?.phone_number);
  const otpCode = String(req.body?.otp_code || '').trim();
  const fullName = String(req.body?.full_name || 'Locataire Immo242').trim();

  if (!phone || !otpCode) {
    return res.status(400).json({
      success: false,
      message: 'Numéro de téléphone et code OTP requis'
    });
  }

  const record = otpStore.get(phone);
  if (!record || record.code !== otpCode || Date.now() > record.expiresAt) {
    return res.status(401).json({
      success: false,
      message: 'Code OTP invalide ou expiré'
    });
  }

  otpStore.delete(phone);

  try {
    // Vérifie si l'utilisateur existe déjà dans la table users
    let { data: user, error: selectError } = await supabase
      .from('users')
      .select('*')
      .eq('phone_number', phone)
      .maybeSingle();

    if (selectError) {
      return res.status(500).json({
        success: false,
        message: 'Erreur lecture base utilisateurs',
        details: selectError.message
      });
    }

    if (!user) {
      const { data: createdUser, error: insertError } = await supabase
        .from('users')
        .insert([
          {
            phone_number: phone,
            full_name: fullName || 'Locataire Immo242',
            password_hash: 'otp_auth_mvp',
            role: 'TENANT'
          }
        ])
        .select()
        .single();

      if (insertError) {
        return res.status(500).json({
          success: false,
          message: 'Erreur création utilisateur',
          details: insertError.message
        });
      }
      user = createdUser;
    }

    const token = jwt.sign(
      { userId: user.id, phone_number: phone, role: user.role || 'TENANT' },
      process.env.JWT_SECRET,
      { expiresIn: '7d' }
    );

    return res.json({
      success: true,
      token,
      user
    });
  } catch (err) {
    return res.status(500).json({
      success: false,
      message: 'Erreur serveur lors de la vérification',
      details: err.message
    });
  }
});

export default router;