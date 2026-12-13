const jwt = require('jsonwebtoken');

const ACCESS_SECRET =
  process.env.JWT_ACCESS_SECRET || 'dev_findit_access_secret_change_me';

function signAccessToken(user) {
  return jwt.sign(
    {
      sub: user.id,
      email: user.email,
      role: user.role,
    },
    ACCESS_SECRET,
    { expiresIn: process.env.JWT_ACCESS_EXPIRES_IN || '2h' }
  );
}

function requireAuth(req, res, next) {
  const header = req.headers.authorization || '';
  if (!header.startsWith('Bearer ')) {
    return res.status(401).json({ error: 'Token autentikasi diperlukan.' });
  }
  const token = header.slice(7).trim();
  try {
    const payload = jwt.verify(token, ACCESS_SECRET);
    req.user = {
      id: payload.sub,
      email: payload.email,
      role: payload.role,
    };
    return next();
  } catch {
    return res
      .status(401)
      .json({ error: 'Sesi tidak valid atau sudah kedaluwarsa.' });
  }
}

function optionalAuth(req, _res, next) {
  const header = req.headers.authorization || '';
  if (header.startsWith('Bearer ')) {
    const token = header.slice(7).trim();
    try {
      const payload = jwt.verify(token, ACCESS_SECRET);
      req.user = {
        id: payload.sub,
        email: payload.email,
        role: payload.role,
      };
    } catch {
      req.user = null;
    }
  }
  return next();
}

module.exports = { signAccessToken, requireAuth, optionalAuth };
