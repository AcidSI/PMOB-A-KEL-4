const fs = require('fs');
const path = require('path');
const multer = require('multer');
const { v4: uuidv4 } = require('uuid');

const UPLOAD_DIR = path.join(__dirname, '..', '..', 'uploads');
fs.mkdirSync(UPLOAD_DIR, { recursive: true });

const ALLOWED_MIME = new Set(['image/jpeg', 'image/png', 'image/webp']);
const EXT_TO_MIME = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.webp': 'image/webp',
};

function resolveMime(file) {
  if (ALLOWED_MIME.has(file.mimetype)) return file.mimetype;
  const ext = path.extname(file.originalname || '').toLowerCase();
  return EXT_TO_MIME[ext] || null;
}

const storage = multer.diskStorage({
  destination: (_req, _file, cb) => cb(null, UPLOAD_DIR),
  filename: (_req, file, cb) => {
    const mime = resolveMime(file);
    const ext =
      mime === 'image/png'
        ? '.png'
        : mime === 'image/webp'
          ? '.webp'
          : '.jpg';
    cb(null, `${uuidv4()}${ext}`);
  },
});

const uploadPhotos = multer({
  storage,
  limits: {
    fileSize: 5 * 1024 * 1024,
    files: 3,
  },
  fileFilter: (_req, file, cb) => {
    const mime = resolveMime(file);
    if (!mime) {
      return cb(new Error('Format foto harus JPEG, PNG, atau WEBP.'));
    }
    file.mimetype = mime;
    return cb(null, true);
  },
});

module.exports = { uploadPhotos, UPLOAD_DIR };
