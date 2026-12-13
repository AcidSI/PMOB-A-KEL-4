const nodemailer = require('nodemailer');

let cachedTransporter = null;

function isSmtpConfigured() {
  return Boolean(
    process.env.SMTP_HOST &&
      process.env.SMTP_USER &&
      process.env.SMTP_PASS
  );
}

function getTransporter() {
  if (cachedTransporter) return cachedTransporter;
  if (!isSmtpConfigured()) return null;

  const port = Number(process.env.SMTP_PORT || 587);
  const secure = process.env.SMTP_SECURE === 'true' || port === 465;

  cachedTransporter = nodemailer.createTransport({
    host: process.env.SMTP_HOST,
    port,
    secure,
    auth: {
      user: process.env.SMTP_USER,
      pass: String(process.env.SMTP_PASS || '').replace(/\s+/g, ''),
    },
  });
  return cachedTransporter;
}

async function sendOtpEmail({ to, fullName, otp }) {
  const transporter = getTransporter();
  const from =
    process.env.SMTP_FROM ||
    process.env.SMTP_USER ||
    'Find!t Unand <no-reply@findit.unand.ac.id>';

  if (!transporter) {
    console.log(
      `[OTP][DEV-MODE] Kode OTP untuk ${to} (${fullName}): ${otp} (berlaku 10 menit)`
    );
    return { sent: false, mode: 'dev-console' };
  }

  const info = await transporter.sendMail({
    from,
    to,
    subject: 'Kode OTP Verifikasi Akun Find!t Universitas Andalas',
    text: [
      `Halo ${fullName},`,
      '',
      `Kode OTP verifikasi akun Find!t Anda adalah: ${otp}`,
      'Kode ini berlaku selama 10 menit dan hanya untuk satu kali pemakaian.',
      '',
      'Jika Anda tidak merasa mendaftar di Find!t, abaikan email ini.',
    ].join('\n'),
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 480px; margin: 0 auto; color: #0f172a;">
        <h2 style="color: #0a5934;">Verifikasi Akun Find!t Unand</h2>
        <p>Halo <strong>${fullName}</strong>,</p>
        <p>Masukkan kode OTP berikut di aplikasi Find!t untuk menyelesaikan pendaftaran akun sivitas Universitas Andalas:</p>
        <div style="font-size: 30px; font-weight: 800; letter-spacing: 8px; background: #ecfdf5; color: #0a5934; padding: 14px 20px; border-radius: 10px; text-align: center; margin: 18px 0;">
          ${otp}
        </div>
        <p style="font-size: 13px; color: #475569;">Kode berlaku 10 menit. Jangan bagikan kode ini kepada siapa pun.</p>
      </div>
    `,
  });

  console.log(
    `[MAIL] OTP terkirim ke ${to} | accepted=${JSON.stringify(info.accepted)} | id=${info.messageId}`
  );
  return { sent: true, mode: 'smtp', messageId: info.messageId };
}

async function sendPasswordResetOtpEmail({ to, fullName, otp }) {
  const transporter = getTransporter();
  const from =
    process.env.SMTP_FROM ||
    process.env.SMTP_USER ||
    'Find!t Unand <no-reply@findit.unand.ac.id>';

  if (!transporter) {
    throw new Error('SMTP belum dikonfigurasi di backend/.env.');
  }

  const info = await transporter.sendMail({
    from,
    to,
    subject: 'Kode OTP Atur Ulang Kata Sandi Find!t Unand',
    text: [
      `Halo ${fullName},`,
      '',
      `Kode OTP untuk mengatur ulang kata sandi Find!t Anda adalah: ${otp}`,
      'Kode berlaku selama 15 menit. Abaikan email ini jika Anda tidak meminta reset kata sandi.',
    ].join('\n'),
    html: `
      <div style="font-family: Arial, sans-serif; max-width: 480px; margin: 0 auto; color: #0f172a;">
        <h2 style="color: #0a5934;">Atur Ulang Kata Sandi Find!t</h2>
        <p>Halo <strong>${fullName}</strong>,</p>
        <p>Masukkan kode OTP berikut di aplikasi Find!t untuk membuat kata sandi baru:</p>
        <div style="font-size: 30px; font-weight: 800; letter-spacing: 8px; background: #ecfdf5; color: #0a5934; padding: 14px 20px; border-radius: 10px; text-align: center; margin: 18px 0;">
          ${otp}
        </div>
        <p style="font-size: 13px; color: #475569;">Kode berlaku 15 menit. Jangan bagikan kepada siapa pun.</p>
      </div>
    `,
  });

  console.log(
    `[MAIL] Reset-OTP terkirim ke ${to} | accepted=${JSON.stringify(info.accepted)} | id=${info.messageId}`
  );
  return { sent: true, messageId: info.messageId };
}

module.exports = { isSmtpConfigured, sendOtpEmail, sendPasswordResetOtpEmail };
