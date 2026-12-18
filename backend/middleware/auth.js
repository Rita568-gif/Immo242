import jwt from 'jsonwebtoken';

const jwtSecret = process.env.JWT_SECRET;

if (!jwtSecret) {
  throw new Error('JWT_SECRET est requis dans backend/.env');
}

// Vérifie le Bearer token et remplit req.user
// req.user = { userId, id (alias), role, email, phone_number, ... }
export function verifyToken(req, res, next) {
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
    const payload = jwt.verify(token, jwtSecret);
    req.user = { ...payload, id: payload.userId ?? payload.id };
    return next();
  } catch {
    return res.status(401).json({
      success: false,
      message: 'Session invalide. Veuillez vous reconnecter.'
    });
  }
}

// Alias utilisé par les routes : tout utilisateur authentifié
export const requireAuth = verifyToken;

export function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      return res.status(403).json({
        success: false,
        message: 'Accès non autorisé.'
      });
    }
    return next();
  };
}

// Administrateur uniquement
export function requireAdmin(req, res, next) {
  if (!req.user || req.user.role !== 'ADMIN') {
    return res.status(403).json({
      success: false,
      message: 'Accès réservé aux administrateurs.'
    });
  }
  return next();
}

// Propriétaire uniquement
export function requireOwner(req, res, next) {
  if (!req.user || req.user.role !== 'LANDLORD') {
    return res.status(403).json({
      success: false,
      message: 'Accès réservé aux propriétaires.'
    });
  }
  return next();
}

export { jwtSecret };
