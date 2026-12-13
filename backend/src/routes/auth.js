const crypto = require('crypto');
const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { v4: uuidv4 } = require('uuid');

const { pool } = require('../config/db');
const { signAccessToken, requireAuth } = require('../middleware/auth');
const { isSmtpConfigured, sendOtpEmail, sendPasswordResetOtpEmail } = require('../services/mailer');

const router = express.Router();

const OTP_EXPIRY_MS = 10 * 60 * 1000;
const OTP_COOLDOWN_MS = 60 * 1000;
const OTP_MAX_ATTEMPTS = 5;

const pendingOtps = new Map();

function sha256(value) {
  return crypto.createHash('sha256').update(value).digest('hex');
}

function generateOtpCode() {
  return String(crypto.randomInt(100000, 1000000));
}

function signRegistrationToken({ email, domain, role }) {
  return jwt.sign(
    { purpose: 'register', email, domain, role },
    process.env.JWT_ACCESS_SECRET,
    { expiresIn: '15m' }
  );
}

function verifyRegistrationToken(token) {
  const payload = jwt.verify(token, process.env.JWT_ACCESS_SECRET);
  if (!payload || payload.purpose !== 'register' || !payload.email) {
    throw new Error('Token registrasi tidak valid.');
  }
  return payload;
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

router.post('/request-otp', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();

    if (!email.includes('@')) {
      return res.status(400).json({ error: 'Format email kampus tidak valid.' });
    }
    const [localPart, domain] = email.split('@');
    if (
      !localPart ||
      !domain ||
      !/^[a-z0-9](?:[a-z0-9._+-]*[a-z0-9])?$/.test(localPart)
    ) {
      return res.status(400).json({ error: 'Format alamat email tidak valid.' });
    }

    const [domains] = await pool.query(
      `SELECT domain, role FROM allowed_email_domains
        WHERE domain = ? AND is_active = 1`,
      [domain]
    );
    if (domains.length === 0) {
      return res.status(400).json({
        error:
          'Gunakan email resmi Universitas Andalas (@student.unand.ac.id, @it.unand.ac.id, atau @unand.ac.id).',
      });
    }

    const [exists] = await pool.query(
      `SELECT id FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1`,
      [email]
    );
    if (exists.length > 0) {
      return res.status(409).json({
        error: 'Email ini sudah terdaftar. Silakan langsung masuk.',
      });
    }

    if (!isSmtpConfigured()) {
      return res.status(503).json({
        error:
          'Layanan kirim email OTP (SMTP) belum diatur di backend/.env. Isi SMTP_HOST, SMTP_USER, dan SMTP_PASS terlebih dahulu.',
      });
    }

    const now = Date.now();
    const prev = pendingOtps.get(email);
    if (prev && now - prev.lastSentAt < OTP_COOLDOWN_MS) {
      const waitSec = Math.ceil((OTP_COOLDOWN_MS - (now - prev.lastSentAt)) / 1000);
      return res.status(429).json({
        error: `Tunggu ${waitSec} detik sebelum meminta kode OTP baru.`,
      });
    }

    const otp = generateOtpCode();
    await sendOtpEmail({
      to: email,
      fullName: 'Sivitas Universitas Andalas',
      otp,
    });

    pendingOtps.set(email, {
      otpHash: sha256(`${email}:${otp}`),
      domain,
      role: domains[0].role,
      expiresAt: now + OTP_EXPIRY_MS,
      lastSentAt: now,
      attempts: 0,
    });

    return res.json({
      ok: true,
      message: `Kode OTP 6 digit telah dikirim ke ${email}.`,
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/verify-registration-otp', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();
    const otp = String(req.body.otp || '').trim();

    if (!email || !/^\d{6}$/.test(otp)) {
      return res
        .status(400)
        .json({ error: 'Email dan kode OTP 6 digit wajib diisi.' });
    }

    const record = pendingOtps.get(email);
    if (!record || Date.now() > record.expiresAt) {
      pendingOtps.delete(email);
      return res.status(400).json({
        error: 'Kode OTP sudah kedaluwarsa. Silakan minta kode OTP baru.',
      });
    }

    if (record.attempts >= OTP_MAX_ATTEMPTS) {
      pendingOtps.delete(email);
      return res.status(429).json({
        error: 'Terlalu banyak percobaan OTP salah. Silakan kirim ulang kode baru.',
      });
    }

    const expected = sha256(`${email}:${otp}`);
    if (expected !== record.otpHash) {
      record.attempts += 1;
      const left = OTP_MAX_ATTEMPTS - record.attempts;
      return res.status(400).json({
        error:
          left > 0
            ? `Kode OTP salah. Sisa ${left} percobaan.`
            : 'Kode OTP salah. Silakan kirim ulang kode baru.',
      });
    }

    pendingOtps.delete(email);
    const registrationToken = signRegistrationToken({
      email,
      domain: record.domain,
      role: record.role,
    });

    return res.json({
      ok: true,
      email,
      registrationToken,
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/register', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();
    const registrationToken = String(req.body.registrationToken || '').trim();
    const fullName = String(req.body.fullName || '')
      .trim()
      .replace(/\s+/g, ' ');
    const password = String(req.body.password || '');
    const campusId = String(req.body.campusId || '').replace(/\s+/g, '');
    const policyVersion = String(req.body.policyVersion || '1.0');

    if (!registrationToken) {
      return res.status(403).json({
        error: 'Verifikasi OTP email kampus wajib diselesaikan terlebih dahulu.',
      });
    }

    let tokenPayload;
    try {
      tokenPayload = verifyRegistrationToken(registrationToken);
    } catch (_) {
      return res.status(403).json({
        error:
          'Sesi verifikasi OTP sudah kedaluwarsa atau tidak valid. Ulangi verifikasi email.',
      });
    }

    if (tokenPayload.email !== email) {
      return res.status(403).json({
        error: 'Email tidak cocok dengan email yang sudah diverifikasi OTP.',
      });
    }

    if (!/^\d{10}$/.test(campusId) && !/^\d{18}$/.test(campusId)) {
      return res.status(400).json({
        error:
          'Nomor Identitas wajib diisi: NIM (10 digit) atau NIP (18 digit) sebagai rekam jejak pertanggungjawaban.',
      });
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
      `SELECT id FROM users WHERE email = ? OR campus_id = ?`,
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
      [
        userId,
        email,
        tokenPayload.domain,
        tokenPayload.role,
        campusId,
        fullName,
        passwordHash,
      ]
    );

    await pool.query(
      `INSERT INTO privacy_consents (user_id, policy_version, ip_address)
       VALUES (?, ?, ?)`,
      [userId, policyVersion, req.ip || null]
    );

    const [created] = await pool.query(`SELECT * FROM users WHERE id = ?`, [
      userId,
    ]);

    return res.status(201).json({
      user: sanitizeUser(created[0]),
    });
  } catch (err) {
    return next(err);
  }
});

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

    if (!user.email_verified_at) {
      return res.status(403).json({
        code: 'EMAIL_NOT_VERIFIED',
        email: user.email,
        error:
          'Akun belum diverifikasi OTP. Silakan masukkan kode OTP yang dikirim ke email kampus Anda.',
      });
    }

    const sessionId = uuidv4();
    const refreshToken = crypto.randomBytes(32).toString('hex');
    const refreshHash = sha256(refreshToken);
    const refreshDays = Number(process.env.JWT_REFRESH_EXPIRES_DAYS || 30);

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

router.post('/forgot-password', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();
    if (!email.includes('@')) {
      return res.status(400).json({ error: 'Format email kampus tidak valid.' });
    }
    if (!isSmtpConfigured()) {
      return res.status(503).json({
        error: 'Layanan kirim email (SMTP) belum diatur di backend/.env.',
      });
    }

    const [users] = await pool.query(
      `SELECT id, email, full_name FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1`,
      [email]
    );
    if (users.length > 0) {
      const user = users[0];
      const otp = generateOtpCode();
      const tokenHash = sha256(`reset:${user.id}:${otp}`);

      await pool.query(
        `UPDATE auth_tokens SET used_at = UTC_TIMESTAMP()
          WHERE user_id = ? AND purpose = 'reset_password' AND used_at IS NULL`,
        [user.id]
      );
      await pool.query(
        `INSERT INTO auth_tokens (id, user_id, purpose, token_hash, expires_at)
         VALUES (?, ?, 'reset_password', ?, DATE_ADD(UTC_TIMESTAMP(), INTERVAL 15 MINUTE))`,
        [uuidv4(), user.id, tokenHash]
      );
      await sendPasswordResetOtpEmail({
        to: user.email,
        fullName: user.full_name,
        otp,
      });
    }

    return res.json({
      ok: true,
      message: 'Jika email terdaftar, kode OTP atur ulang kata sandi telah dikirim.',
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/reset-password', async (req, res, next) => {
  try {
    const email = String(req.body.email || '')
      .trim()
      .toLowerCase();
    const otp = String(req.body.otp || '').trim();
    const newPassword = String(req.body.newPassword || '');

    if (!email || !/^\d{6}$/.test(otp)) {
      return res
        .status(400)
        .json({ error: 'Email dan kode OTP 6 digit wajib diisi.' });
    }
    if (
      newPassword.length < 8 ||
      !/[A-Za-z]/.test(newPassword) ||
      !/\d/.test(newPassword)
    ) {
      return res.status(400).json({
        error: 'Kata sandi baru minimal 8 karakter dengan huruf dan angka.',
      });
    }

    const [users] = await pool.query(
      `SELECT id FROM users WHERE email = ? AND deleted_at IS NULL LIMIT 1`,
      [email]
    );
    if (users.length === 0) {
      return res.status(400).json({ error: 'Kode OTP salah atau kedaluwarsa.' });
    }
    const userId = users[0].id;
    const expectedHash = sha256(`reset:${userId}:${otp}`);

    const [tokens] = await pool.query(
      `SELECT id FROM auth_tokens
        WHERE user_id = ? AND purpose = 'reset_password'
          AND token_hash = ? AND used_at IS NULL
          AND expires_at > UTC_TIMESTAMP()
        ORDER BY created_at DESC LIMIT 1`,
      [userId, expectedHash]
    );
    if (tokens.length === 0) {
      return res.status(400).json({
        error: 'Kode OTP salah atau sudah kedaluwarsa.',
      });
    }

    const passwordHash = await bcrypt.hash(newPassword, 10);
    await pool.query(
      `UPDATE auth_tokens SET used_at = UTC_TIMESTAMP() WHERE id = ?`,
      [tokens[0].id]
    );
    await pool.query(
      `UPDATE users SET password_hash = ?, password_changed_at = UTC_TIMESTAMP() WHERE id = ?`,
      [passwordHash, userId]
    );
    return res.json({ ok: true, message: 'Kata sandi berhasil diperbarui.' });
  } catch (err) {
    return next(err);
  }
});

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
