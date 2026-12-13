const { v4: uuidv4 } = require('uuid');
const { pool } = require('../config/db');
const { sendPushToUser } = require('./fcm');

const NOTIFICATION_THRESHOLD = 60;

function haversineMeters(lat1, lon1, lat2, lon2) {
  if (
    lat1 === null ||
    lon1 === null ||
    lat2 === null ||
    lon2 === null ||
    lat1 === undefined ||
    lon1 === undefined ||
    lat2 === undefined ||
    lon2 === undefined
  ) {
    return null;
  }
  const toRad = (deg) => (deg * Math.PI) / 180;
  const R = 6371000;
  const dLat = toRad(Number(lat2) - Number(lat1));
  const dLon = toRad(Number(lon2) - Number(lon1));
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(Number(lat1))) *
      Math.cos(toRad(Number(lat2))) *
      Math.sin(dLon / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

function tokenize(text) {
  return new Set(
    String(text || '')
      .toLowerCase()
      .replace(/[^a-z0-9\s]/g, ' ')
      .split(/\s+/)
      .filter((t) => t.length >= 2)
  );
}

function textSimilarity(a, b) {
  const tokensA = tokenize(
    `${a.name} ${a.description} ${a.brand || ''} ${a.color_id || ''}`
  );
  const tokensB = tokenize(
    `${b.name} ${b.description} ${b.brand || ''} ${b.color_id || ''}`
  );
  if (tokensA.size === 0 || tokensB.size === 0) return 0;
  let overlap = 0;
  for (const t of tokensA) {
    if (tokensB.has(t)) overlap++;
  }
  const union = new Set([...tokensA, ...tokensB]).size;
  return (overlap / union) * 100;
}

function locationScore(a, b) {
  const dist = haversineMeters(
    a.latitude,
    a.longitude,
    b.latitude,
    b.longitude
  );
  if (dist === null) {
    return a.location_text.toLowerCase() === b.location_text.toLowerCase()
      ? 80
      : 40;
  }
  if (dist <= 200) return 100;
  if (dist >= 1200) return 0;
  return ((1200 - dist) / 1000) * 100;
}

function timeScore(lostStart, foundStart) {
  const lostMs = new Date(lostStart).getTime();
  const foundMs = new Date(foundStart).getTime();
  const diffDays = (foundMs - lostMs) / (1000 * 60 * 60 * 24);
  if (diffDays < -1) return null; // Found terlalu lama sebelum Lost
  if (diffDays <= 0) return 100;
  if (diffDays >= 7) return 0;
  return ((7 - diffDays) / 7) * 100;
}

function categoryMultiplier(catA, catB) {
  if (catA === catB) return 1.0;
  if (catA === 'other' || catB === 'other') return 0.7;
  return null;
}

/**
 * Menghitung kecocokan otomatis (FR-M01) untuk seluruh pasangan laporan
 * Lost & Found aktif, menyimpannya ke tabel `matches`, dan memicu notifikasi
 * `notifications` + FCM push notification (FR-M02).
 */
async function refreshMatches() {
  const [lostRows] = await pool.query(
    `SELECT * FROM reports WHERE type = 'lost' AND status = 'active'`
  );
  const [foundRows] = await pool.query(
    `SELECT * FROM reports WHERE type = 'found' AND status = 'active'`
  );

  let createdCount = 0;

  for (const lost of lostRows) {
    for (const found of foundRows) {
      if (lost.owner_id === found.owner_id) continue;
      const mult = categoryMultiplier(lost.category_id, found.category_id);
      if (mult === null) continue;

      const tScore = timeScore(lost.event_start, found.event_start);
      if (tScore === null) continue;

      const txtScore = textSimilarity(lost, found);
      const locScore = locationScore(lost, found);
      const total = Math.min(
        100,
        (txtScore * 0.4 + locScore * 0.35 + tScore * 0.25) * mult
      );

      if (total < NOTIFICATION_THRESHOLD) continue;

      const [existing] = await pool.query(
        `SELECT id FROM matches WHERE lost_report_id = ? AND found_report_id = ?`,
        [lost.id, found.id]
      );

      if (existing.length > 0) {
        await pool.query(
          `UPDATE matches
              SET text_score = ?, location_score = ?, time_score = ?,
                  category_multiplier = ?, score = ?
            WHERE id = ?`,
          [
            txtScore.toFixed(2),
            locScore.toFixed(2),
            tScore.toFixed(2),
            mult.toFixed(2),
            total.toFixed(2),
            existing[0].id,
          ]
        );
      } else {
        const matchId = uuidv4();
        await pool.query(
          `INSERT INTO matches
            (id, lost_report_id, lost_type, found_report_id, found_type,
             text_score, location_score, time_score, category_multiplier,
             score, status, algorithm_version)
           VALUES (?, ?, 'lost', ?, 'found', ?, ?, ?, ?, ?, 'suggested', 'v1')`,
          [
            matchId,
            lost.id,
            found.id,
            txtScore.toFixed(2),
            locScore.toFixed(2),
            tScore.toFixed(2),
            mult.toFixed(2),
            total.toFixed(2),
          ]
        );
        createdCount++;

        const title = `Potensi kecocokan ${Math.round(total)}%`;
        const body = `Laporan "${lost.name}" berpotensi cocok dengan temuan "${found.name}".`;

        for (const recipientId of [lost.owner_id, found.owner_id]) {
          const notifId = uuidv4();
          await pool.query(
            `INSERT INTO notifications
              (id, recipient_id, type, title, body, report_id, match_id)
             VALUES (?, ?, 'matching', ?, ?, ?, ?)`,
            [notifId, recipientId, title, body, found.id, matchId]
          );

          const [uRows] = await pool.query(
            `SELECT match_alerts_enabled FROM users WHERE id = ?`,
            [recipientId]
          );
          if (uRows[0]?.match_alerts_enabled) {
            const push = await sendPushToUser(recipientId, {
              title,
              body,
              data: {
                type: 'matching',
                matchId,
                itemId: found.id,
              },
            });
            if (push.sent > 0) {
              await pool.query(
                `UPDATE notifications SET push_sent_at = UTC_TIMESTAMP() WHERE id = ?`,
                [notifId]
              );
            }
          }
        }
      }
    }
  }

  return { createdCount };
}

module.exports = { refreshMatches };
