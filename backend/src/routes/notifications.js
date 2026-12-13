const express = require('express');
const { pool } = require('../config/db');
const { requireAuth } = require('../middleware/auth');

const router = express.Router();

// GET /api/notifications
router.get('/', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, type, title, body, report_id, match_id, claim_id,
              read_at, push_sent_at, created_at
         FROM notifications
        WHERE recipient_id = ?
        ORDER BY created_at DESC
        LIMIT 100`,
      [req.user.id]
    );
    return res.json({ notifications: rows });
  } catch (err) {
    return next(err);
  }
});

// PATCH /api/notifications/:id/read
router.patch('/:id/read', requireAuth, async (req, res, next) => {
  try {
    await pool.query(
      `UPDATE notifications
          SET read_at = UTC_TIMESTAMP()
        WHERE id = ? AND recipient_id = ? AND read_at IS NULL`,
      [req.params.id, req.user.id]
    );
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

// POST /api/notifications/read-all
router.post('/read-all', requireAuth, async (req, res, next) => {
  try {
    await pool.query(
      `UPDATE notifications
          SET read_at = UTC_TIMESTAMP()
        WHERE recipient_id = ? AND read_at IS NULL`,
      [req.user.id]
    );
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
