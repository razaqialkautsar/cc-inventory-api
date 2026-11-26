// Inventory API — Express + MySQL (AWS RDS)
// Cloud Computing Week 12 — Track A (EC2 + RDS MySQL)

require('dotenv').config();
const express = require('express');
const mysql = require('mysql2/promise');

const app = express();
app.use(express.json());

const pool = mysql.createPool({
  host: process.env.DB_HOST,
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  waitForConnections: true,
  connectionLimit: 5,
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

// Health check — bukti API bisa konek ke RDS
app.get('/health', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT NOW() AS db_time, DATABASE() AS db_name');
    res.json({ status: 'ok', db: 'connected', ...rows[0] });
  } catch (err) {
    res.status(500).json({ status: 'error', db: 'disconnected', message: err.message });
  }
});

// CREATE
app.post('/items', async (req, res) => {
  const { name, category = null, quantity = 0, location = null } = req.body || {};
  if (!name) return res.status(400).json({ message: 'name wajib diisi' });
  try {
    const [result] = await pool.query(
      'INSERT INTO items (name, category, quantity, location) VALUES (?, ?, ?, ?)',
      [name, category, quantity, location]
    );
    const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [result.insertId]);
    res.status(201).json(rows[0]);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// READ semua
app.get('/items', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT * FROM items ORDER BY id');
    res.json(rows);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// READ satu
app.get('/items/:id', async (req, res) => {
  try {
    const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [req.params.id]);
    if (rows.length === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
    res.json(rows[0]);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// UPDATE (field yang tidak dikirim tetap pakai nilai lama)
app.put('/items/:id', async (req, res) => {
  const { name, category, quantity, location } = req.body || {};
  try {
    const [result] = await pool.query(
      `UPDATE items SET
         name = COALESCE(?, name),
         category = COALESCE(?, category),
         quantity = COALESCE(?, quantity),
         location = COALESCE(?, location)
       WHERE id = ?`,
      [name ?? null, category ?? null, quantity ?? null, location ?? null, req.params.id]
    );
    if (result.affectedRows === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
    const [rows] = await pool.query('SELECT * FROM items WHERE id = ?', [req.params.id]);
    res.json(rows[0]);
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

// DELETE
app.delete('/items/:id', async (req, res) => {
  try {
    const [result] = await pool.query('DELETE FROM items WHERE id = ?', [req.params.id]);
    if (result.affectedRows === 0) return res.status(404).json({ message: 'item tidak ditemukan' });
    res.json({ message: `item ${req.params.id} dihapus` });
  } catch (err) {
    res.status(500).json({ message: err.message });
  }
});

const PORT = Number(process.env.PORT || 3000);

initDb()
  .then(() => {
    app.listen(PORT, '0.0.0.0', () => console.log(`Inventory API jalan di port ${PORT}`));
  })
  .catch((err) => {
    console.error('Gagal konek ke database:', err.message);
    process.exit(1);
  });
