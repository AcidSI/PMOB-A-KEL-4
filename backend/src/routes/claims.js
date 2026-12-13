const express = require('express');
const { v4: uuidv4 } = require('uuid');

const { pool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');
const { sendPushToUser } = require('../services/fcm');

const router = express.Router();

// GET /api/claims — daftar klaim terkait pengguna (sebagai pengklaim atau penemu)
router.get('/', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT c.*,
              f.name AS found_name, f.location_text AS found_location,
              f.owner_id AS owner_id, f.status AS found_status,
              l.id AS lost_report_id, l.name AS lost_name
         FROM claims c
         JOIN reports f ON f.id = c.found_report_id
         JOIN matches m ON m.id = c.match_id
         JOIN reports l ON l.id = m.lost_report_id
        WHERE c.claimant_id = ? OR f.owner_id = ?
        ORDER BY c.created_at DESC`,
      [req.user.id, req.user.id]
    );
    return res.json({ claims: rows });
  } catch (err) {
    return next(err);
  }
});

// POST /api/claims — ajukan klaim baru (tanpa nomor WhatsApp)
router.post('/', requireAuth, async (req, res, next) => {
  try {
    const { matchId, answers = '', reason = '', evidence = '' } = req.body;
    if (!matchId || !String(reason).trim()) {
      return res
        .status(400)
        .json({ error: 'matchId dan alasan kepemilikan wajib diisi.' });
    }

    // Cek suspensi klaim (3 penolakan dalam 7 hari)
    const [susp] = await pool.query(
      `SELECT ends_at FROM claim_suspensions
        WHERE user_id = ? AND ends_at > UTC_TIMESTAMP()
        ORDER BY ends_at DESC LIMIT 1`,
      [req.user.id]
    );
    if (susp.length > 0) {
      return res.status(403).json({
        error: `Hak klaim Anda ditangguhkan hingga ${susp[0].ends_at}.`,
      });
    }

    const [matchRows] = await pool.query(
      `SELECT m.*, f.owner_id AS found_owner_id, f.name AS found_name,
              f.status AS found_status, l.status AS lost_status
         FROM matches m
         JOIN reports f ON f.id = m.found_report_id
         JOIN reports l ON l.id = m.lost_report_id
        WHERE m.id = ?`,
      [matchId]
    );
    if (matchRows.length === 0) {
      return res.status(404).json({ error: 'Kecocokan tidak ditemukan.' });
    }
    const match = matchRows[0];
    if (match.found_owner_id === req.user.id) {
      return res
        .status(400)
        .json({ error: 'Anda tidak dapat mengklaim laporan milik sendiri.' });
    }
    if (match.found_status !== 'active' || match.lost_status !== 'active') {
      return res
        .status(400)
        .json({ error: 'Laporan sudah tidak aktif untuk diklaim.' });
    }

    const claimId = uuidv4();
    await pool.query(
      `INSERT INTO claims
        (id, match_id, found_report_id, found_type, claimant_id,
         answers, reason, evidence, status)
       VALUES (?, ?, ?, 'found', ?, ?, ?, ?, 'pending')`,
      [
        claimId,
        matchId,
        match.found_report_id,
        req.user.id,
        String(answers).trim(),
        String(reason).trim(),
        String(evidence).trim(),
      ]
    );

    await pool.query(`UPDATE matches SET status = 'claimed' WHERE id = ?`, [
      matchId,
    ]);
    await pool.query(
      `UPDATE reports SET status = 'in_verification' WHERE id IN (?, ?)`,
      [match.found_report_id, match.lost_report_id]
    );

    const notifId = uuidv4();
    const title = 'Klaim baru masuk';
    const body = `Ada pengajuan klaim baru untuk "${match.found_name}".`;
    await pool.query(
      `INSERT INTO notifications
        (id, recipient_id, type, title, body, report_id, match_id, claim_id)
       VALUES (?, ?, 'claim_new', ?, ?, ?, ?, ?)`,
      [
        notifId,
        match.found_owner_id,
        title,
        body,
        match.found_report_id,
        matchId,
        claimId,
      ]
    );
    await sendPushToUser(match.found_owner_id, {
      title,
      body,
      data: { type: 'matching', matchId, claimId },
    });

    const [created] = await pool.query(`SELECT * FROM claims WHERE id = ?`, [
      claimId,
    ]);
    return res.status(201).json({ claim: created[0] });
  } catch (err) {
    if (err.code === 'ER_DUP_ENTRY') {
      return res.status(409).json({
        error: 'Anda sudah memiliki klaim aktif untuk laporan ini.',
      });
    }
    return next(err);
  }
});

// PATCH /api/claims/:id/decide — penemu menyetujui atau menolak klaim
router.patch('/:id/decide', requireAuth, async (req, res, next) => {
  try {
    const approve = Boolean(req.body.approve);
    const [rows] = await pool.query(
      `SELECT c.*, f.owner_id, f.name AS found_name, m.lost_report_id
         FROM claims c
         JOIN reports f ON f.id = c.found_report_id
         JOIN matches m ON m.id = c.match_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = rows[0];
    if (claim.owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Hanya penemu barang yang dapat memutuskan klaim.' });
    }
    if (claim.status !== 'pending') {
      return res.status(400).json({ error: 'Klaim ini sudah diputuskan.' });
    }

    const nextStatus = approve ? 'approved' : 'rejected';
    await pool.query(
      `UPDATE claims SET status = ?, decided_at = UTC_TIMESTAMP() WHERE id = ?`,
      [nextStatus, claim.id]
    );

    if (!approve) {
      await pool.query(`UPDATE matches SET status = 'viewed' WHERE id = ?`, [
        claim.match_id,
      ]);
      await pool.query(
        `UPDATE reports SET status = 'active' WHERE id IN (?, ?) AND status = 'in_verification'`,
        [claim.found_report_id, claim.lost_report_id]
      );

      // Cek 3 penolakan dalam 7 hari -> suspensi 7 hari
      const [rej] = await pool.query(
        `SELECT COUNT(*) AS cnt FROM claims
          WHERE claimant_id = ? AND status = 'rejected'
            AND decided_at >= DATE_SUB(UTC_TIMESTAMP(), INTERVAL 7 DAY)`,
        [claim.claimant_id]
      );
      if (rej[0].cnt >= 3) {
        await pool.query(
          `INSERT INTO claim_suspensions (user_id, starts_at, ends_at, reason)
           VALUES (?, UTC_TIMESTAMP(), DATE_ADD(UTC_TIMESTAMP(), INTERVAL 7 DAY),
                   '3 klaim ditolak dalam 7 hari')`,
          [claim.claimant_id]
        );
      }
    } else {
      const title = 'Klaim disetujui · Chat terbuka';
      const body = `Penemu menyetujui klaim "${claim.found_name}". Buka chat serah terima di aplikasi.`;
      await pool.query(
        `INSERT INTO notifications
          (id, recipient_id, type, title, body, report_id, match_id, claim_id)
         VALUES (?, ?, 'claim_approved', ?, ?, ?, ?, ?)`,
        [
          uuidv4(),
          claim.claimant_id,
          title,
          body,
          claim.found_report_id,
          claim.match_id,
          claim.id,
        ]
      );
      await sendPushToUser(claim.claimant_id, {
        title,
        body,
        data: {
          type: 'chat',
          claimId: claim.id,
          itemName: claim.found_name,
          senderLabel: 'Penemu Barang',
          verified: 'true',
        },
      });
    }

    return res.json({ ok: true, status: nextStatus });
  } catch (err) {
    return next(err);
  }
});

// POST /api/claims/:id/revoke — batalkan persetujuan jika penemu tertipu
// Riwayat chat tetap disimpan permanen sebagai bukti audit, laporan dibuka lagi.
router.post('/:id/revoke', requireAuth, async (req, res, next) => {
  try {
    const reason = String(req.body.reason || '').trim();
    if (!reason) {
      return res
        .status(400)
        .json({ error: 'Alasan pembatalan persetujuan wajib diisi.' });
    }
    const [rows] = await pool.query(
      `SELECT c.*, f.owner_id, f.name AS found_name, f.status AS found_status,
              m.lost_report_id
         FROM claims c
         JOIN reports f ON f.id = c.found_report_id
         JOIN matches m ON m.id = c.match_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = rows[0];
    if (claim.owner_id !== req.user.id) {
      return res.status(403).json({
        error: 'Hanya penemu yang dapat membatalkan persetujuan klaim.',
      });
    }
    if (claim.status !== 'approved' || claim.found_status === 'resolved') {
      return res.status(400).json({
        error: 'Persetujuan hanya dapat dibatalkan sebelum barang selesai diserahkan.',
      });
    }

    await pool.query(
      `UPDATE claims SET status = 'rejected', decided_at = UTC_TIMESTAMP() WHERE id = ?`,
      [claim.id]
    );
    await pool.query(`UPDATE matches SET status = 'viewed' WHERE id = ?`, [
      claim.match_id,
    ]);
    await pool.query(
      `UPDATE reports SET status = 'active' WHERE id IN (?, ?)`,
      [claim.found_report_id, claim.lost_report_id]
    );
    await pool.query(
      `INSERT IGNORE INTO report_flags
        (id, report_id, claim_id, reporter_id, reported_user_id, reason, note)
       VALUES (?, ?, ?, ?, ?, 'fake', ?)`,
      [
        uuidv4(),
        claim.found_report_id,
        claim.id,
        req.user.id,
        claim.claimant_id,
        `Persetujuan dibatalkan penemu: ${reason}`,
      ]
    );

    return res.json({ ok: true, status: 'rejected' });
  } catch (err) {
    return next(err);
  }
});

// POST /api/claims/:id/confirm-resolution — konfirmasi serah terima 2 pihak
router.post('/:id/confirm-resolution', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT c.*, f.owner_id, m.lost_report_id
         FROM claims c
         JOIN reports f ON f.id = c.found_report_id
         JOIN matches m ON m.id = c.match_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = rows[0];
    if (claim.status !== 'approved') {
      return res
        .status(400)
        .json({ error: 'Klaim harus disetujui terlebih dahulu.' });
    }

    if (req.user.id === claim.claimant_id) {
      await pool.query(
        `UPDATE claims SET claimant_confirmed_at = UTC_TIMESTAMP() WHERE id = ?`,
        [claim.id]
      );
    } else if (req.user.id === claim.owner_id) {
      await pool.query(
        `UPDATE claims SET owner_confirmed_at = UTC_TIMESTAMP() WHERE id = ?`,
        [claim.id]
      );
    } else {
      return res.status(403).json({ error: 'Bukan pihak terkait klaim.' });
    }

    const [updated] = await pool.query(`SELECT * FROM claims WHERE id = ?`, [
      claim.id,
    ]);
    const bothConfirmed =
      Boolean(updated[0].claimant_confirmed_at) &&
      Boolean(updated[0].owner_confirmed_at);

    if (bothConfirmed) {
      await pool.query(
        `UPDATE reports SET status = 'resolved', resolved_at = UTC_TIMESTAMP()
          WHERE id IN (?, ?)`,
        [claim.found_report_id, claim.lost_report_id]
      );
    }

    return res.json({ claim: updated[0], resolved: bothConfirmed });
  } catch (err) {
    return next(err);
  }
});

// GET /api/claims/:id/comments — riwayat chat permanen (append-only)
router.get('/:id/comments', requireAuth, async (req, res, next) => {
  try {
    const [claims] = await pool.query(
      `SELECT c.*, f.owner_id FROM claims c
         JOIN reports f ON f.id = c.found_report_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (claims.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = claims[0];
    if (claim.claimant_id !== req.user.id && claim.owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Hanya penemu dan pengklaim yang dapat melihat chat.' });
    }
    const [comments] = await pool.query(
      `SELECT id, claim_id, sender_id, message, created_at
         FROM claim_comments
        WHERE claim_id = ?
        ORDER BY created_at ASC`,
      [claim.id]
    );
    return res.json({ comments });
  } catch (err) {
    return next(err);
  }
});

// POST /api/claims/:id/comments — kirim pesan chat (HANYA bila status=approved)
// Sengaja tidak ada endpoint PUT/PATCH/DELETE agar riwayat tak bisa dihapus.
router.post('/:id/comments', requireAuth, async (req, res, next) => {
  try {
    const message = String(req.body.message || '').trim();
    if (!message || message.length > 500) {
      return res.status(400).json({ error: 'Pesan 1–500 karakter wajib diisi.' });
    }

    const [claims] = await pool.query(
      `SELECT c.*, f.owner_id, f.name AS found_name, f.status AS found_status
         FROM claims c
         JOIN reports f ON f.id = c.found_report_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (claims.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = claims[0];
    if (claim.claimant_id !== req.user.id && claim.owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Hanya pihak yang terlibat yang dapat mengirim pesan.' });
    }
    if (claim.status !== 'approved') {
      return res.status(403).json({
        error:
          'Chat dalam aplikasi hanya terbuka setelah penemu menyetujui verifikasi klaim.',
      });
    }
    if (claim.found_status === 'resolved') {
      return res.status(400).json({
        error: 'Serah terima sudah selesai; riwayat chat diarsipkan permanen.',
      });
    }

    const commentId = uuidv4();
    await pool.query(
      `INSERT INTO claim_comments (id, claim_id, sender_id, message)
       VALUES (?, ?, ?, ?)`,
      [commentId, claim.id, req.user.id, message]
    );

    const recipientId =
      req.user.id === claim.claimant_id ? claim.owner_id : claim.claimant_id;
    const senderLabel =
      req.user.id === claim.owner_id ? 'Penemu Barang' : 'Pengklaim Barang';

    await pool.query(
      `INSERT INTO notifications
        (id, recipient_id, type, title, body, report_id, match_id, claim_id)
       VALUES (?, ?, 'chat', ?, ?, ?, ?, ?)`,
      [
        uuidv4(),
        recipientId,
        `${senderLabel} · ${claim.found_name}`,
        message.slice(0, 300),
        claim.found_report_id,
        claim.match_id,
        claim.id,
      ]
    );

    // Kirim FCM dengan payload Direct Reply untuk notifikasi Android luar aplikasi
    await sendPushToUser(recipientId, {
      title: `${senderLabel} · ${claim.found_name}`,
      body: message,
      data: {
        type: 'chat',
        claimId: claim.id,
        itemName: claim.found_name,
        senderLabel,
        verified: 'true',
      },
    });

    const [created] = await pool.query(
      `SELECT id, claim_id, sender_id, message, created_at
         FROM claim_comments WHERE id = ?`,
      [commentId]
    );
    return res.status(201).json({ comment: created[0] });
  } catch (err) {
    return next(err);
  }
});

// POST /api/claims/:id/report-abuse — laporkan pengguna / indikasi pemerasan
router.post('/:id/report-abuse', requireAuth, async (req, res, next) => {
  try {
    const allowedReasons = new Set([
      'extortion',
      'harassment',
      'fake',
      'other',
    ]);
    const reason = allowedReasons.has(req.body.reason)
      ? req.body.reason
      : 'other';
    const note = req.body.note ? String(req.body.note).trim() : null;

    const [claims] = await pool.query(
      `SELECT c.*, f.owner_id FROM claims c
         JOIN reports f ON f.id = c.found_report_id
        WHERE c.id = ?`,
      [req.params.id]
    );
    if (claims.length === 0) {
      return res.status(404).json({ error: 'Klaim tidak ditemukan.' });
    }
    const claim = claims[0];
    if (claim.claimant_id !== req.user.id && claim.owner_id !== req.user.id) {
      return res.status(403).json({ error: 'Bukan pihak terkait klaim.' });
    }

    const reportedUserId =
      req.user.id === claim.claimant_id ? claim.owner_id : claim.claimant_id;

    await pool.query(
      `INSERT INTO report_flags
        (id, report_id, claim_id, reporter_id, reported_user_id, reason, note)
       VALUES (?, ?, ?, ?, ?, ?, ?)`,
      [
        uuidv4(),
        claim.found_report_id,
        claim.id,
        req.user.id,
        reportedUserId,
        reason,
        note,
      ]
    );
    return res.status(201).json({ ok: true });
  } catch (err) {
    if (err.code === 'ER_DUP_ENTRY') {
      return res.status(409).json({
        error: 'Laporan pelanggaran dengan alasan ini sudah tercatat.',
      });
    }
    return next(err);
  }
});

module.exports = router;
