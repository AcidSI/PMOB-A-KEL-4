const express = require('express');
const { pool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');
const { refreshMatches } = require('../services/matchingEngine');

const router = express.Router();

// GET /api/matches — daftar kecocokan milik pengguna
router.get('/', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT m.*,
              l.name AS lost_name, l.location_text AS lost_location, l.owner_id AS lost_owner_id,
              f.name AS found_name, f.location_text AS found_location, f.owner_id AS found_owner_id
         FROM matches m
         JOIN reports l ON l.id = m.lost_report_id
         JOIN reports f ON f.id = m.found_report_id
        WHERE m.status <> 'dismissed'
          AND (l.owner_id = ? OR f.owner_id = ?)
        ORDER BY m.score DESC`,
      [req.user.id, req.user.id]
    );
    return res.json({ matches: rows });
  } catch (err) {
    return next(err);
  }
});

// POST /api/matches/refresh
router.post('/refresh', requireAuth, async (_req, res, next) => {
  try {
    const result = await refreshMatches();
    return res.json(result);
  } catch (err) {
    return next(err);
  }
});

// PATCH /api/matches/:id/view
router.patch('/:id/view', requireAuth, async (req, res, next) => {
  try {
    await pool.query(
      `UPDATE matches SET status = 'viewed' WHERE id = ? AND status = 'suggested'`,
      [req.params.id]
    );
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

// PATCH /api/matches/:id/dismiss
router.patch('/:id/dismiss', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT m.status, l.owner_id AS lost_owner_id, f.owner_id AS found_owner_id
         FROM matches m
         JOIN reports l ON l.id = m.lost_report_id
         JOIN reports f ON f.id = m.found_report_id
        WHERE m.id = ?`,
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Kecocokan tidak ditemukan.' });
    }
    const row = rows[0];
    if (row.lost_owner_id !== req.user.id && row.found_owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Anda tidak berhak mengabaikan kecocokan ini.' });
    }
    if (row.status === 'claimed') {
      return res.status(400).json({
        error: 'Kecocokan dengan klaim aktif tidak dapat diabaikan.',
      });
    }
    await pool.query(`UPDATE matches SET status = 'dismissed' WHERE id = ?`, [
      req.params.id,
    ]);
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
