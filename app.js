// Inventory API: Express + MySQL (AWS RDS)
// Cloud Computing, Track A (EC2 + RDS MySQL)

require('dotenv').config();
const fs = require('fs');
const express = require('express');
const mysql = require('mysql2/promise');

const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '10kb' }));

// Koneksi ke RDS lewat TLS kalau DB_SSL_CA diisi (path ke CA bundle RDS)
const ssl = process.env.DB_SSL_CA
  ? { ca: fs.readFileSync(process.env.DB_SSL_CA), rejectUnauthorized: true }
  : undefined;

const pool = mysql.createPool({
  host: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  ssl,
  waitForConnections: true,
  connectionLimit: 5,
  connectTimeout: 10000,
  enableKeepAlive: true,
});

// Bikin tabel kalau belum ada
async function initDb() {
  await pool.query(`
    CREATE TABLE IF NOT EXISTS items (
      id INT AUTO_INCREMENT PRIMARY KEY,
      name VARCHAR(100) NOT NULL,
      category VARCHAR(50),
      quantity INT NOT NULL DEFAULT 0,
      location VARCHAR(100),
      created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
    )
  `);
}

// Log satu baris per request (masuk ke journald kalau jalan sebagai service)
app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    console.log(`${req.method} ${req.originalUrl} ${res.statusCode} ${Date.now() - start}ms`);
  });
  next();
});

// Header keamanan dasar untuk API JSON
app.use((req, res, next) => {
  res.set({
    'X-Content-Type-Options': 'nosniff',
    'X-Frame-Options': 'DENY',
    'Content-Security-Policy': "default-src 'none'",
    'Referrer-Policy': 'no-referrer',
  });
  next();
});

// Express 4 tidak menangkap error dari handler async, jadi diteruskan manual ke error handler
const wrap = (fn) => (req, res, next) => fn(req, res, next).catch(next);

class ValidationError extends Error {}

const MAX_QUANTITY = 1000000;
const TEXT_LIMITS = { name: 100, category: 50, location: 100 };

function parseId(raw) {
  if (!/^[1-9][0-9]{0,9}$/.test(raw) || Number(raw) > 2147483647) {
    throw new ValidationError('id harus bilangan bulat positif');
  }
  return Number(raw);
}

function checkText(field, value, required) {
  if (value === undefined || value === null) {
    if (required) throw new ValidationError(`${field} wajib diisi`);
    return null;
  }
  if (typeof value !== 'string') throw new ValidationError(`${field} harus berupa teks`);
  const text = value.trim();
  if (required && text.length === 0) throw new ValidationError(`${field} wajib diisi`);
  if (text.length > TEXT_LIMITS[field]) {
    throw new ValidationError(`${field} maksimal ${TEXT_LIMITS[field]} karakter`);
  }
  return text;
}

function checkQuantity(value) {
  if (value === undefined || value === null) return null;
  if (!Number.isInteger(value) || value < 0 || value > MAX_QUANTITY) {
    throw new ValidationError(`quantity harus bilangan bulat 0 sampai ${MAX_QUANTITY}`);
  }
  return value;
}

function bodyOf(req) {
  const body = req.body;
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    throw new ValidationError('body harus objek JSON');
  }
  return body;
}

// Health check: bukti API bisa konek ke RDS
app.get('/health', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT NOW() AS db_time, DATABASE() AS db_name');
    res.json({ status: 'ok', db: 'connected', ...rows[0] });
  } catch (err) {
    console.error('Health check gagal:', err.code || err.message);
    res.status(503).json({ status: 'error', db: 'disconnected' });
  }
});

// CREATE
app.post('/items', wrap(async (req, res) => {
  const body = bodyOf(req);
  const name = checkText('name', body.name, true);
  const category = checkText('category', body.category, false);
  const location = checkText('location', body.location, false);
  const quantity = checkQuantity(body.quantity) ?? 0;

  const [result] = await pool.query(
    'INSERT INTO items (name, category, quantity, location) VALUES (?, ?, ?, ?)',
    [name, category, quantity, location]
  );
  const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [result.insertId]);
  res.status(201).json(rows[0]);
}));

// READ semua
app.get('/items', wrap(async (req, res) => {
  const [rows] = await pool.query('SELECT * FROM items ORDER BY id');
  res.json(rows);
}));

// READ satu
app.get('/items/:id', wrap(async (req, res) => {
  const id = parseId(req.params.id);
  const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [id]);
  if (rows.length === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
  res.json(rows[0]);
}));

// UPDATE (field yang tidak dikirim tetap pakai nilai lama)
app.put('/items/:id', wrap(async (req, res) => {
  const id = parseId(req.params.id);
  const body = bodyOf(req);
  const name = body.name === undefined || body.name === null ? null : checkText('name', body.name, true);
  const category = checkText('category', body.category, false);
  const location = checkText('location', body.location, false);
  const quantity = checkQuantity(body.quantity);
  if ([name, category, quantity, location].every((v) => v === null)) {
    throw new ValidationError('kirim minimal satu field: name, category, quantity, location');
  }

  const [result] = await pool.query(
    `UPDATE items SET
       name = COALESCE(?, name),
       category = COALESCE(?, category),
       quantity = COALESCE(?, quantity),
       location = COALESCE(?, location)
     WHERE id = ?`,
    [name, category, quantity, location, id]
  );
  if (result.affectedRows === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
  const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [id]);
  res.json(rows[0]);
}));

// DELETE
app.delete('/items/:id', wrap(async (req, res) => {
  const id = parseId(req.params.id);
  const [result] = await pool.query('DELETE FROM items WHERE id = ?', [id]);
  if (result.affectedRows === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
  res.json({ message: `item ${id} dihapus` });
}));

// Route lain
app.use((req, res) => {
  res.status(404).json({ message: 'endpoint tidak ditemukan' });
});

// Error handler: detail error hanya dicatat di log server, tidak dikirim ke klien
// eslint-disable-next-line no-unused-vars
app.use((err, req, res, next) => {
  if (err instanceof ValidationError) return res.status(400).json({ message: err.message });
  if (err.type === 'entity.parse.failed') return res.status(400).json({ message: 'body JSON tidak valid' });
  if (err.type === 'entity.too.large') return res.status(413).json({ message: 'body terlalu besar' });
  console.error(`Error di ${req.method} ${req.originalUrl}:`, err.code || '', err.message);
  res.status(500).json({ message: 'terjadi kesalahan di server' });
});

const PORT = Number(process.env.PORT || 3000);

initDb()
  .then(() => {
    const server = app.listen(PORT, '0.0.0.0', () => {
      console.log(`Inventory API jalan di port ${PORT} (koneksi DB ${ssl ? 'TLS' : 'tanpa TLS'})`);
    });

    // Berhenti dengan rapi saat systemd mengirim SIGTERM
    const shutdown = (signal) => {
      console.log(`${signal} diterima, menutup server`);
      server.close(() => pool.end().finally(() => process.exit(0)));
      setTimeout(() => process.exit(1), 10000).unref();
    };
    process.on('SIGTERM', () => shutdown('SIGTERM'));
    process.on('SIGINT', () => shutdown('SIGINT'));
  })
  .catch((err) => {
    console.error('Gagal konek ke database:', err.code || '', err.message);
    process.exit(1);
  });
