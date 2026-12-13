const express = require('express');
const { pool } = require('../config/db');

const router = express.Router();

router.get('/categories', async (_req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, name, examples, is_sensitive, is_fallback, sort_order
         FROM categories
        WHERE is_active = 1
        ORDER BY sort_order ASC`
    );
    return res.json({ categories: rows });
  } catch (err) {
    return next(err);
  }
});

router.get('/colors', async (_req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, name, swatch_argb, sort_order
         FROM item_colors
        ORDER BY sort_order ASC`
    );
    return res.json({ colors: rows });
  } catch (err) {
    return next(err);
  }
});

router.get('/landmarks', async (_req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT id, name, latitude, longitude, sort_order
         FROM campus_landmarks
        WHERE is_active = 1
        ORDER BY sort_order ASC`
    );
    return res.json({ landmarks: rows });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
