const crypto = require('crypto');
const express = require('express');
const bcrypt = require('bcryptjs');
const { v4: uuidv4 } = require('uuid');

const { pool } = require('../config/db');
const { signAccessToken, requireAuth } = require('../middleware/auth');

const router = express.Router();

const STUDENT_LOCAL_REGEX = /^(\d{10})_([a-z]+)$/;

function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

function sanitizeUser(row) {
  return {
    id: row.id,
    email: row.email,
    role: row.role,
    campusId: row.campus_id,
    fullName: row.full_name,
    avatarUrl: row.avatar_url,
    emailVerified: Boolean(row.email_verified_at),
    matchAlertsEnabled: Boolean(row.match_alerts_enabled),
    createdAt: row.created_at,
  };
}

// POST /api/auth/register
router.post('/register', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();
    const fullName = String(req.body.fullName || '')
      .trim()
      .replace(/\s+/g, ' ');
    const password = String(req.body.password || '');
    const campusIdInput = String(req.body.campusId || '').trim();
    const policyVersion = String(req.body.policyVersion || '1.0');

    if (!email.includes('@')) {
      return res.status(400).json({ error: 'Format email kampus tidak valid.' });
    }
    const [localPart, domain] = email.split('@');

    const [domains] = await pool.query(
      `SELECT domain, role FROM allowed_email_domains
        WHERE domain = ? AND is_active = 1`,
      [domain]
    );
    if (domains.length === 0) {
      return res.status(400).json({
        error: 'Gunakan email resmi civitas Universitas Andalas.',
      });
    }
    const { role } = domains[0];

    let campusId = campusIdInput || null;
    if (role === 'student') {
      const m = STUDENT_LOCAL_REGEX.exec(localPart);
      if (!m) {
        return res.status(400).json({
          error:
            'Email mahasiswa harus berformat NIM_namadepan@student.unand.ac.id.',
        });
      }
      campusId = m[1];
    }

    if (fullName.length < 3 || fullName.length > 50) {
      return res.status(400).json({ error: 'Nama lengkap 3–50 karakter.' });
    }
    if (
      password.length < 8 ||
      !/[A-Za-z]/.test(password) ||
      !/\d/.test(password)
    ) {
      return res.status(400).json({
        error: 'Kata sandi minimal 8 karakter dengan kombinasi huruf dan angka.',
      });
    }

    const [exists] = await pool.query(
      `SELECT id FROM users WHERE email = ? OR (campus_id IS NOT NULL AND campus_id = ?)`,
      [email, campusId]
    );
    if (exists.length > 0) {
      return res
        .status(409)
        .json({ error: 'Email atau NIM/NIP sudah terdaftar.' });
    }

    const userId = uuidv4();
    const passwordHash = await bcrypt.hash(password, 10);

    await pool.query(
      `INSERT INTO users
        (id, email, email_domain, role, campus_id, full_name, password_hash,
         email_verified_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, UTC_TIMESTAMP())`,
      [userId, email, domain, role, campusId, fullName, passwordHash]
    );

    await pool.query(
      `INSERT INTO privacy_consents (user_id, policy_version, ip_address)
       VALUES (?, ?, ?)`,
      [userId, policyVersion, req.ip || null]
    );

    const [created] = await pool.query(`SELECT * FROM users WHERE id = ?`, [
      userId,
    ]);
    return res.status(201).json({ user: sanitizeUser(created[0]) });
  } catch (err) {
    return next(err);
  }
});

// POST /api/auth/login
router.post('/login', async (req, res, next) => {
  try {
    const identity = String(req.body.identity || '')
      .trim()
      .toLowerCase();
    const password = String(req.body.password || '');
    const deviceName = String(req.body.deviceName || 'Android').slice(0, 100);
    const fcmInstallationId = req.body.fcmInstallationId
      ? String(req.body.fcmInstallationId).trim()
      : null;

    if (!identity || !password) {
      return res
        .status(400)
        .json({ error: 'Identitas dan kata sandi wajib diisi.' });
    }

    // Cek lockout 5 kali gagal dalam 5 menit terakhir (`login_attempts`).
    const [attempts] = await pool.query(
      `SELECT COUNT(*) AS failed_count
         FROM login_attempts
        WHERE identity_key = ?
          AND succeeded = 0
          AND created_at >= DATE_SUB(UTC_TIMESTAMP(), INTERVAL 5 MINUTE)`,
      [identity]
    );
    if (attempts[0].failed_count >= 5) {
      return res.status(429).json({
        error:
          'Terlalu banyak percobaan gagal. Silakan tunggu 5 menit sebelum mencoba lagi.',
      });
    }

    const [users] = await pool.query(
      `SELECT * FROM users
        WHERE (email = ? OR campus_id = ?)
          AND deleted_at IS NULL
          AND login_enabled = 1
        LIMIT 1`,
      [identity, identity]
    );

    const user = users[0];
    const valid = user
      ? await bcrypt.compare(password, user.password_hash)
      : false;

    await pool.query(
      `INSERT INTO login_attempts
        (identity_key, user_id, succeeded, ip_address, user_agent)
       VALUES (?, ?, ?, ?, ?)`,
      [
        identity,
        user ? user.id : null,
        valid ? 1 : 0,
        req.ip || null,
        String(req.headers['user-agent'] || '').slice(0, 255),
      ]
    );

    if (!valid || !user) {
      return res
        .status(401)
        .json({ error: 'Identitas atau kata sandi salah.' });
    }

    const sessionId = uuidv4();
    const refreshToken = crypto.randomBytes(32).toString('hex');
    const refreshHash = sha256(refreshToken);
    const refreshDays = Number(process.env.JWT_REFRESH_EXPIRES_DAYS || 30);

    // Pastikan fcm_installation_id aktif tidak bentrok dengan sesi lama.
    if (fcmInstallationId) {
      await pool.query(
        `UPDATE user_sessions
            SET fcm_installation_id = NULL
          WHERE fcm_installation_id = ? AND revoked_at IS NULL`,
        [fcmInstallationId]
      );
    }

    await pool.query(
      `INSERT INTO user_sessions
        (id, user_id, refresh_token_hash, device_name, fcm_installation_id,
         fcm_updated_at, ip_address, expires_at)
       VALUES (?, ?, ?, ?, ?, IF(? IS NOT NULL, UTC_TIMESTAMP(), NULL), ?,
         DATE_ADD(UTC_TIMESTAMP(), INTERVAL ? DAY))`,
      [
        sessionId,
        user.id,
        refreshHash,
        deviceName,
        fcmInstallationId,
        fcmInstallationId,
        req.ip || null,
        refreshDays,
      ]
    );

    await pool.query(
      `UPDATE users SET last_login_at = UTC_TIMESTAMP() WHERE id = ?`,
      [user.id]
    );

    const accessToken = signAccessToken(user);
    return res.json({
      accessToken,
      refreshToken,
      sessionId,
      user: sanitizeUser(user),
    });
  } catch (err) {
    return next(err);
  }
});

// POST /api/auth/fcm-token — simpan/perbarui Firebase Installation ID perangkat
router.post('/fcm-token', requireAuth, async (req, res, next) => {
  try {
    const fcmInstallationId = String(req.body.fcmInstallationId || '').trim();
    const sessionId = req.body.sessionId ? String(req.body.sessionId) : null;
    if (!fcmInstallationId) {
      return res
        .status(400)
        .json({ error: 'fcmInstallationId wajib diisi.' });
    }

    await pool.query(
      `UPDATE user_sessions
          SET fcm_installation_id = NULL
        WHERE fcm_installation_id = ? AND revoked_at IS NULL`,
      [fcmInstallationId]
    );

    if (sessionId) {
      await pool.query(
        `UPDATE user_sessions
            SET fcm_installation_id = ?, fcm_updated_at = UTC_TIMESTAMP()
          WHERE id = ? AND user_id = ? AND revoked_at IS NULL`,
        [fcmInstallationId, sessionId, req.user.id]
      );
    } else {
      await pool.query(
        `UPDATE user_sessions
            SET fcm_installation_id = ?, fcm_updated_at = UTC_TIMESTAMP()
          WHERE user_id = ? AND revoked_at IS NULL
          ORDER BY created_at DESC
          LIMIT 1`,
        [fcmInstallationId, req.user.id]
      );
    }

    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

// GET /api/auth/me
router.get('/me', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT * FROM users WHERE id = ? AND deleted_at IS NULL`,
      [req.user.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Akun tidak ditemukan.' });
    }
    return res.json({ user: sanitizeUser(rows[0]) });
  } catch (err) {
    return next(err);
  }
});

// PATCH /api/auth/profile
router.patch('/profile', requireAuth, async (req, res, next) => {
  try {
    const updates = [];
    const params = [];

    if (req.body.fullName !== undefined) {
      const fullName = String(req.body.fullName).trim().replace(/\s+/g, ' ');
      if (fullName.length < 3 || fullName.length > 50) {
        return res.status(400).json({ error: 'Nama lengkap 3–50 karakter.' });
      }
      updates.push('full_name = ?');
      params.push(fullName);
    }
    if (req.body.matchAlertsEnabled !== undefined) {
      updates.push('match_alerts_enabled = ?');
      params.push(req.body.matchAlertsEnabled ? 1 : 0);
    }
    if (updates.length === 0) {
      return res.status(400).json({ error: 'Tidak ada data yang diperbarui.' });
    }

    params.push(req.user.id);
    await pool.query(
      `UPDATE users SET ${updates.join(', ')} WHERE id = ?`,
      params
    );

    const [rows] = await pool.query(`SELECT * FROM users WHERE id = ?`, [
      req.user.id,
    ]);
    return res.json({ user: sanitizeUser(rows[0]) });
  } catch (err) {
    return next(err);
  }
});

// POST /api/auth/logout
router.post('/logout', requireAuth, async (req, res, next) => {
  try {
    const refreshToken = req.body.refreshToken
      ? sha256(String(req.body.refreshToken))
      : null;
    if (refreshToken) {
      await pool.query(
        `UPDATE user_sessions
            SET revoked_at = UTC_TIMESTAMP()
          WHERE refresh_token_hash = ? AND user_id = ?`,
        [refreshToken, req.user.id]
      );
    } else {
      await pool.query(
        `UPDATE user_sessions
            SET revoked_at = UTC_TIMESTAMP()
          WHERE user_id = ? AND revoked_at IS NULL`,
        [req.user.id]
      );
    }
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
