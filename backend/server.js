import express from 'express';
import cors from 'cors';
import dotenv from 'dotenv';
import authRoutes from './route/auth.js';
import propertyRoutes from './route/properties.js';
import certificationRoutes from './route/certifications.js';
import userRoutes from './route/users.js';
import visitRoutes from './route/visits.js';

dotenv.config();

const app = express();
const PORT = process.env.PORT || 3000;

app.use(cors());
app.use(express.json());

// Route de test pour vérifier que le serveur tourne
app.get('/', (req, res) => {
  res.json({ status: 'OK', service: 'Immo242 API' });
});

// Routes d'authentification (+242 + OTP)
app.use('/auth', authRoutes);
app.use('/properties', propertyRoutes);
app.use('/', certificationRoutes); // /verification, /admin/verifications
app.use('/', userRoutes); // /users/me
app.use('/visits', visitRoutes);

// Gestion des erreurs multer (fichier trop volumineux, format invalide...)
app.use((err, req, res, next) => {
  if (err && err.name === 'MulterError') {
    const status = err.code === 'LIMIT_FILE_SIZE' ? 413 : 400;
    return res.status(status).json({ success: false, message: err.message });
  }
  if (err && err.statusCode === 400) {
    return res.status(400).json({ success: false, message: err.message });
  }
  return next(err);
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`Serveur Immo242 démarré sur http://0.0.0.0:${PORT}`);
});