const fs = require('fs');
const admin = require('firebase-admin');
const { pool } = require('../config/db');

let initialized = false;

function initFcm() {
  if (initialized) return true;
  try {
    let credential = null;
    if (process.env.FIREBASE_SERVICE_ACCOUNT_JSON) {
      const parsed = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT_JSON);
      credential = admin.credential.cert(parsed);
    } else if (
      process.env.FIREBASE_SERVICE_ACCOUNT_PATH &&
      fs.existsSync(process.env.FIREBASE_SERVICE_ACCOUNT_PATH)
    ) {
      const raw = fs.readFileSync(
        process.env.FIREBASE_SERVICE_ACCOUNT_PATH,
        'utf8'
      );
      credential = admin.credential.cert(JSON.parse(raw));
    }
    if (!credential) {
      return false;
    }
    admin.initializeApp({ credential });
    initialized = true;
    return true;
  } catch (err) {
    console.warn('[FCM] Inisialisasi dilewati:', err.message);
    return false;
  }
}

/**
 * Mengirim push notification FCM ke seluruh sesi aktif pengguna di tabel
 * `user_sessions` (hanya memakai FCM untuk notifikasi, BUKAN Firebase DB).
 */
async function sendPushToUser(userId, { title, body, data = {} }) {
  if (!initFcm()) return { sent: 0, skipped: true };

  const [rows] = await pool.query(
    `SELECT fcm_installation_id
       FROM user_sessions
      WHERE user_id = ?
        AND revoked_at IS NULL
        AND expires_at > UTC_TIMESTAMP()
        AND fcm_installation_id IS NOT NULL`,
    [userId]
  );

  const tokens = rows.map((r) => r.fcm_installation_id).filter(Boolean);
  if (tokens.length === 0) return { sent: 0, skipped: false };

  const stringData = {};
  for (const [k, v] of Object.entries(data)) {
    if (v !== undefined && v !== null) stringData[k] = String(v);
  }

  // Khusus pesan chat terverifikasi, kirim data payload agar Android
  // memunculkan aksi Direct Reply ("Balas") di luar aplikasi.
  const isChatDirectReply = stringData.type === 'chat';

  const message = isChatDirectReply
    ? {
        tokens,
        data: { ...stringData, title, message: body },
        android: { priority: 'high' },
      }
    : {
        tokens,
        notification: { title, body },
        data: stringData,
        android: { priority: 'high' },
      };

  const response = await admin.messaging().sendEachForMulticast(message);
  return {
    sent: response.successCount,
    failed: response.failureCount,
  };
}

module.exports = { initFcm, sendPushToUser };
