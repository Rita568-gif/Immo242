import express from 'express';
import jwt from 'jsonwebtoken';
import bcrypt from 'bcrypt';
import { supabase } from '../db/supabase.js';
import { verifyToken, requireRole } from '../middleware/auth.js';

const router = express.Router();
const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret) {
  throw new Error('JWT_SECRET est requis dans backend/.env');
}

function publicUser(user) {
  if (!user) return user;
  const { password_hash: _passwordHash, ...safeUser } = user;
  return safeUser;
}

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
      jwtSecret,
      { expiresIn: '7d' }
    );

    return res.json({
      success: true,
      token,
      user: publicUser(user)
    });
  } catch (err) {
    return res.status(500).json({
      success: false,
      message: 'Erreur serveur lors de la vérification',
      details: err.message
    });
  }
});

// ROUTE D'INSCRIPTION (Email + Mot de passe uniquement)
router.post('/register', async (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');

  if (!email || !password) {
    return res.status(400).json({ success: false, message: 'Email et mot de passe requis.' });
  }

  try {
    // 1. Vérifier si l'utilisateur existe déjà
    const { data: existingUser, error: existingError } = await supabase
      .from('users')
      .select('id')
      .eq('email', email)
      .maybeSingle();

    if (existingError) {
      return res.status(500).json({
        success: false,
        message: 'Erreur lors de la vérification de l\'email'
      });
    }

    if (existingUser) {
      return res.status(400).json({ success: false, message: 'Cet email est déjà utilisé.' });
    }

    // 2. Hacher le mot de passe
    const salt = await bcrypt.genSalt(10);
    const hashedPassword = await bcrypt.hash(password, salt);

    // 3. Générer un faux numéro de téléphone temporaire (basé sur le timestamp)
    // Cela évite l'erreur de contrainte d'unicité et sera modifié plus tard dans le profil
    const tempPhone = `+24206${Date.now().toString().slice(-7)}`;

    // 4. Créer l'utilisateur dans Supabase
    const { data: newUser, error: insertError } = await supabase
      .from('users')
      .insert([
        {
          full_name: email.split('@')[0],
          email,
          password_hash: hashedPassword,
          role: 'LANDLORD',
          phone_number: tempPhone // Numéro temporaire unique
        }
      ])
      .select()
      .single();

    if (insertError) {
      console.error("Erreur Supabase :", insertError); // Affiche l'erreur dans la console
      return res.status(500).json({ 
        success: false, 
        message: 'Erreur création utilisateur', 
        details: insertError.message 
      });
    }

    return res.status(201).json({
      success: true,
      message: 'Compte propriétaire créé avec succès',
      user: publicUser(newUser)
    });

  } catch (err) {
    console.error("Erreur Serveur :", err);
    return res.status(500).json({ success: false, message: 'Erreur serveur', details: err.message });
  }
});

// Ajoute ceci juste en dessous de la route /register dans auth.js
router.post('/login', async (req, res) => {
  const email = String(req.body?.email || '').trim().toLowerCase();
  const password = String(req.body?.password || '');

  if (!email || !password) {
    return res.status(400).json({ success: false, message: 'Email et mot de passe requis.' });
  }

  try {
    // 1. Trouver l'utilisateur
    const { data: user, error } = await supabase
      .from('users')
      .select('*')
      .eq('email', email)
      .maybeSingle();

    if (!user || error) {
      return res.status(401).json({ success: false, message: 'Email ou mot de passe incorrect.' });
    }

    // 2. Vérifier le mot de passe
    const validPassword = await bcrypt.compare(password, user.password_hash);
    if (!validPassword) {
      return res.status(401).json({ success: false, message: 'Email ou mot de passe incorrect.' });
    }

    // 3. Générer le Token JWT
    const token = jwt.sign(
      { userId: user.id, email: user.full_name, role: user.role },
      jwtSecret,
      { expiresIn: '7d' }
    );

    return res.json({ success: true, token, user: publicUser(user) });

  } catch (err) {
    return res.status(500).json({ success: false, message: 'Erreur serveur', details: err.message });
  }
});

// GET /auth/me — profil de l'utilisateur connecté
router.get('/me', verifyToken, async (req, res) => {
  const { data: user, error } = await supabase
    .from('users')
    .select('*')
    .eq('id', req.user.userId)
    .maybeSingle();

  if (error || !user) {
    return res.status(404).json({ success: false, message: 'Utilisateur introuvable.' });
  }

  return res.json({ success: true, user: publicUser(user) });
});

// PATCH /auth/me — modification du profil propriétaire
router.patch('/me', verifyToken, requireRole('LANDLORD'), async (req, res) => {
  const updates = {};

  if (req.body?.full_name !== undefined) {
    const fullName = String(req.body.full_name || '').trim();
    if (!fullName) {
      return res.status(400).json({ success: false, message: 'Le nom complet est requis.' });
    }
    updates.full_name = fullName;
  }

  if (req.body?.email !== undefined) {
    const email = String(req.body.email || '').trim().toLowerCase();
    if (!email || !email.includes('@')) {
      return res.status(400).json({ success: false, message: 'Adresse e-mail invalide.' });
    }
    const { data: existing } = await supabase
      .from('users')
      .select('id')
      .eq('email', email)
      .neq('id', req.user.userId)
      .maybeSingle();
    if (existing) {
      return res.status(400).json({ success: false, message: 'Cet email est déjà utilisé.' });
    }
    updates.email = email;
  }

  if (req.body?.phone_number !== undefined) {
    const phone = normalizeCongoPhone(req.body.phone_number);
    if (!phone) {
      return res.status(400).json({
        success: false,
        message: 'Numéro invalide. Utilisez le format +24206..., +24205... ou +24204...'
      });
    }
    updates.phone_number = phone;
  }

  if (Object.keys(updates).length === 0) {
    return res.status(400).json({ success: false, message: 'Aucune modification fournie.' });
  }

  const { data: user, error } = await supabase
    .from('users')
    .update(updates)
    .eq('id', req.user.userId)
    .select()
    .single();

  if (error) {
    console.error('Erreur mise à jour profil:', error);
    return res.status(500).json({ success: false, message: 'Impossible de mettre à jour le profil.' });
  }

  return res.json({ success: true, user: publicUser(user) });
});

// GET /auth/notifications — notifications de l'utilisateur connecté
router.get('/notifications', verifyToken, async (req, res) => {
  const { data, error } = await supabase
    .from('notifications')
    .select('*')
    .eq('user_id', String(req.user.userId))
    .order('created_at', { ascending: false })
    .limit(30);

  if (error) {
    console.error('Erreur lecture notifications:', error);
    return res.status(500).json({ success: false, message: 'Impossible de charger les notifications.' });
  }

  return res.json({ success: true, notifications: data || [] });
});

export default router;