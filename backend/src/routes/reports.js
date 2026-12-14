const express = require('express');
const { v4: uuidv4 } = require('uuid');

const { pool } = require('../config/db');
const { requireAuth, optionalAuth } = require('../middleware/auth');
const { uploadPhotos } = require('../middleware/upload');
const { refreshMatches } = require('../services/matchingEngine');

const router = express.Router();

async function attachPhotosAndEdits(reports) {
  if (reports.length === 0) return [];
  const ids = reports.map((r) => r.id);
  const [photos] = await pool.query(
    `SELECT id, report_id, position, storage_key, mime_type, source, taken_at
       FROM report_photos
      WHERE report_id IN (?)
      ORDER BY position ASC`,
    [ids]
  );
  const [edits] = await pool.query(
    `SELECT report_id, edited_at, fields
       FROM report_edits
      WHERE report_id IN (?)
      ORDER BY edited_at ASC`,
    [ids]
  );

  const photosByReport = new Map();
  for (const p of photos) {
    if (!photosByReport.has(p.report_id)) photosByReport.set(p.report_id, []);
    photosByReport.get(p.report_id).push({
      id: p.id,
      position: p.position,
      url: `/uploads/${p.storage_key}`,
      mimeType: p.mime_type,
      source: p.source,
      takenAt: p.taken_at,
    });
  }

  const editsByReport = new Map();
  for (const e of edits) {
    if (!editsByReport.has(e.report_id)) editsByReport.set(e.report_id, []);
    editsByReport.get(e.report_id).push({
      at: e.edited_at,
      fields: typeof e.fields === 'string' ? JSON.parse(e.fields) : e.fields,
    });
  }

  return reports.map((r) => ({
    ...r,
    photos: photosByReport.get(r.id) || [],
    editHistory: editsByReport.get(r.id) || [],
  }));
}

router.get('/', optionalAuth, async (req, res, next) => {
  try {
    const viewerId = req.user?.id || null;
    const { type, categoryId, q } = req.query;

    const where = [
      `r.status <> 'removed'`,
      `(r.status <> 'expired' OR r.owner_id = ?)`,
    ];
    const params = [viewerId || ''];

    if (type === 'lost' || type === 'found') {
      where.push('r.type = ?');
      params.push(type);
    }
    if (categoryId) {
      where.push('r.category_id = ?');
      params.push(String(categoryId));
    }
    if (q) {
      where.push('(r.name LIKE ? OR r.description LIKE ? OR r.location_text LIKE ?)');
      const like = `%${String(q).trim()}%`;
      params.push(like, like, like);
    }

    const [rows] = await pool.query(
      `SELECT r.*, u.full_name AS owner_name
         FROM reports r
         LEFT JOIN users u ON u.id = r.owner_id
        WHERE ${where.join(' AND ')}
        ORDER BY r.created_at DESC`,
      params
    );
    const enriched = await attachPhotosAndEdits(rows);
    return res.json({ reports: enriched });
  } catch (err) {
    return next(err);
  }
});

router.get('/:id', optionalAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(
      `SELECT r.*, u.full_name AS owner_name
         FROM reports r
         LEFT JOIN users u ON u.id = r.owner_id
        WHERE r.id = ? AND r.status <> 'removed'`,
      [req.params.id]
    );
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Laporan tidak ditemukan.' });
    }
    const [report] = await attachPhotosAndEdits(rows);

    if (req.user?.id === report.owner_id) {
      const [priv] = await pool.query(
        `SELECT secret_detail, no_secret_declared
           FROM report_private
          WHERE report_id = ?`,
        [report.id]
      );
      report.privateDetail = priv[0] || null;
    }

    return res.json({ report });
  } catch (err) {
    return next(err);
  }
});

router.post(
  '/',
  requireAuth,
  uploadPhotos.array('photos', 3),
  async (req, res, next) => {
    try {
      const type = req.body.type === 'found' ? 'found' : 'lost';
      const name = String(req.body.name || '').trim();
      const description = String(req.body.description || '').trim();
      const categoryId = String(req.body.categoryId || 'other').trim();
      const locationText = String(req.body.locationText || '').trim();
      const eventStart = req.body.eventStart
        ? new Date(req.body.eventStart)
        : new Date();
      const eventEnd = req.body.eventEnd ? new Date(req.body.eventEnd) : null;
      const secretDetail = req.body.secretDetail
        ? String(req.body.secretDetail).trim()
        : null;
      const noSecretDeclared =
        req.body.noSecretDeclared === true ||
        req.body.noSecretDeclared === 'true';

      if (!name || !description || !locationText) {
        return res.status(400).json({
          error: 'Nama barang, deskripsi, dan lokasi wajib diisi.',
        });
      }

      const id = `rpt-${uuidv4()}`;
      const expiryDays = type === 'found' ? 30 : 90;
      const colorText = req.body.colorText
        ? String(req.body.colorText).trim().slice(0, 30)
        : null;

      await pool.query(
        `INSERT INTO reports
          (id, type, origin, owner_id, name, description, category_id,
           color_id, legacy_color_text, brand, location_text, latitude, longitude,
           is_location_approximate, event_start, event_end, keeping,
           keeping_note, has_unverified_photo, status, expires_at)
         VALUES (?, ?, 'form', ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?,
           'active', DATE_ADD(UTC_TIMESTAMP(), INTERVAL ? DAY))`,
        [
          id,
          type,
          req.user.id,
          name,
          description,
          categoryId,
          req.body.colorId || null,
          colorText,
          req.body.brand || null,
          locationText,
          req.body.latitude ?? null,
          req.body.longitude ?? null,
          req.body.isLocationApproximate ? 1 : 0,
          eventStart,
          eventEnd,
          req.body.keeping || null,
          req.body.keepingNote || null,
          req.body.hasUnverifiedPhoto ? 1 : 0,
          expiryDays,
        ]
      );

      if (type === 'found') {
        await pool.query(
          `INSERT INTO report_private
            (report_id, secret_detail, no_secret_declared)
           VALUES (?, ?, ?)`,
          [id, secretDetail, noSecretDeclared ? 1 : 0]
        );
      }

      const files = req.files || [];
      for (let i = 0; i < files.length; i++) {
        const f = files[i];
        await pool.query(
          `INSERT INTO report_photos
            (id, report_id, position, storage_key, mime_type, size_bytes, source)
           VALUES (?, ?, ?, ?, ?, ?, ?)`,
          [
            uuidv4(),
            id,
            i,
            f.filename,
            f.mimetype,
            f.size,
            type === 'found' ? 'camera' : 'gallery',
          ]
        );
      }

      const matchResult = await refreshMatches();

      const [rows] = await pool.query(`SELECT * FROM reports WHERE id = ?`, [
        id,
      ]);
      const [report] = await attachPhotosAndEdits(rows);
      return res.status(201).json({
        report,
        matchesCreated: matchResult.createdCount,
      });
    } catch (err) {
      return next(err);
    }
  }
);

router.patch('/:id', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(`SELECT * FROM reports WHERE id = ?`, [
      req.params.id,
    ]);
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Laporan tidak ditemukan.' });
    }
    const current = rows[0];
    if (current.owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Hanya pemilik laporan yang dapat mengubah.' });
    }
    if (!['active', 'in_verification'].includes(current.status)) {
      return res
        .status(400)
        .json({ error: 'Laporan dengan status ini tidak dapat diubah.' });
    }

    const allowed = [
      ['name', 'name', 'nama'],
      ['description', 'description', 'deskripsi'],
      ['locationText', 'location_text', 'lokasi'],
      ['colorId', 'color_id', 'warna'],
      ['colorText', 'legacy_color_text', 'warna'],
      ['brand', 'brand', 'merek'],
      ['keepingNote', 'keeping_note', 'keterangan penitipan'],
    ];
    if (current.status === 'active') {
      allowed.push(
        ['categoryId', 'category_id', 'kategori'],
        ['latitude', 'latitude', 'titik peta'],
        ['longitude', 'longitude', 'titik peta']
      );
    }

    const sets = [];
    const params = [];
    const changedLabels = [];
    for (const [bodyKey, col, label] of allowed) {
      if (req.body[bodyKey] !== undefined && req.body[bodyKey] !== current[col]) {
        sets.push(`${col} = ?`);
        params.push(req.body[bodyKey]);
        if (!changedLabels.includes(label)) changedLabels.push(label);
      }
    }

    if (sets.length > 0) {
      params.push(current.id);
      await pool.query(
        `UPDATE reports SET ${sets.join(', ')} WHERE id = ?`,
        params
      );
      await pool.query(
        `INSERT INTO report_edits (report_id, fields) VALUES (?, ?)`,
        [current.id, JSON.stringify(changedLabels)]
      );
      await refreshMatches();
    }

    const [updated] = await pool.query(`SELECT * FROM reports WHERE id = ?`, [
      current.id,
    ]);
    const [report] = await attachPhotosAndEdits(updated);
    return res.json({ report });
  } catch (err) {
    return next(err);
  }
});

router.delete('/:id', requireAuth, async (req, res, next) => {
  try {
    const [rows] = await pool.query(`SELECT * FROM reports WHERE id = ?`, [
      req.params.id,
    ]);
    if (rows.length === 0) {
      return res.status(404).json({ error: 'Laporan tidak ditemukan.' });
    }
    const current = rows[0];
    if (current.owner_id !== req.user.id) {
      return res
        .status(403)
        .json({ error: 'Hanya pemilik laporan yang dapat menghapus.' });
    }
    if (current.status === 'in_verification') {
      return res.status(400).json({
        error: 'Laporan tidak dapat dihapus selama dalam verifikasi klaim.',
      });
    }

    await pool.query(
      `UPDATE reports
          SET status_before_removed = status,
              status = 'removed',
              removed_by = 'owner',
              removed_at = UTC_TIMESTAMP()
        WHERE id = ?`,
      [current.id]
    );
    return res.json({ ok: true });
  } catch (err) {
    return next(err);
  }
});

router.post('/:id/flag', requireAuth, async (req, res, next) => {
  try {
    const reason = String(req.body.reason || 'other');
    const note = req.body.note ? String(req.body.note).trim() : null;
    await pool.query(
      `INSERT INTO report_flags (id, report_id, reporter_id, reason, note)
       VALUES (?, ?, ?, ?, ?)`,
      [uuidv4(), req.params.id, req.user.id, reason, note]
    );
    return res.status(201).json({ ok: true });
  } catch (err) {
    if (err.code === 'ER_DUP_ENTRY') {
      return res
        .status(409)
        .json({ error: 'Anda sudah melaporkan laporan ini sebelumnya.' });
    }
    return next(err);
  }
});

module.exports = router;
