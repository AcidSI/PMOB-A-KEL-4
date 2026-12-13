require('dotenv').config();

const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const morgan = require('morgan');

const { testConnection } = require('./config/db');
const { UPLOAD_DIR } = require('./middleware/upload');
const { initFcm } = require('./services/fcm');

const authRoutes = require('./routes/auth');
const masterRoutes = require('./routes/master');
const reportRoutes = require('./routes/reports');
const matchRoutes = require('./routes/matches');
const claimRoutes = require('./routes/claims');
const notificationRoutes = require('./routes/notifications');

const app = express();
const PORT = Number(process.env.PORT || 3000);

app.use(helmet({ crossOriginResourcePolicy: false }));
app.use(cors());
app.use(morgan('dev'));
app.use(express.json({ limit: '2mb' }));
app.use('/uploads', express.static(UPLOAD_DIR));

app.get('/health', async (_req, res) => {
  try {
    await testConnection();
    res.json({
      status: 'ok',
      service: 'findit-backend',
      database: 'mysql-connected',
      fcmEnabled: initFcm(),
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    res.status(503).json({
      status: 'degraded',
      database: 'disconnected',
      error: err.message,
    });
  }
});

app.use('/api/auth', authRoutes);
app.use('/api/master', masterRoutes);
app.use('/api/reports', reportRoutes);
app.use('/api/matches', matchRoutes);
app.use('/api/claims', claimRoutes);
app.use('/api/notifications', notificationRoutes);

app.use((_req, res) => {
  res.status(404).json({ error: 'Endpoint tidak ditemukan.' });
});

app.use((err, _req, res, _next) => {
  console.error('[ERROR]', err);
  res.status(err.status || 500).json({
    error: err.message || 'Terjadi kesalahan pada server.',
  });
});

app.listen(PORT, '0.0.0.0', () => {
  console.log(`Find!t Backend API berjalan di http://0.0.0.0:${PORT}`);
});
