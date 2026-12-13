const fs = require('fs');
const path = require('path');
const multer = require('multer');
const { v4: uuidv4 } = require('uuid');

const UPLOAD_DIR = path.join(__dirname, '..', '..', 'uploads');
fs.mkdirSync(UPLOAD_DIR, { recursive: true });

const ALLOWED_MIME = new Set(['image/jpeg', 'image/png', 'image/webp']);

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, UPLOAD_DIR),
  filename: (_req, file, cb) => {
    const ext =
      file.mimetype === 'image/png'
        ? '.png'
        : file.mimetype === 'image/webp'
          ? '.webp'
          : '.jpg';
    cb(null, `${uuidv4()}${ext}`);
  },
});

const uploadPhotos = multer({
  storage,
  limits: {
    fileSize: 5 * 1024 * 1024, // 5 MB per foto (NFR-05)
    files: 3, // Maksimal 3 foto per laporan
  },
  fileFilter: (_req, file, cb) => {
    if (!ALLOWED_MIME.has(file.mimetype)) {
      return cb(new Error('Format foto harus JPEG, PNG, atau WEBP.'));
    }
    return cb(null, true);
  },
});

module.exports = { uploadPhotos, UPLOAD_DIR };
