-- Schema untuk database inventorydb di RDS MySQL
CREATE DATABASE IF NOT EXISTS inventorydb;
USE inventorydb;

CREATE TABLE IF NOT EXISTS items (
  id INT AUTO_INCREMENT PRIMARY KEY,
  name VARCHAR(100) NOT NULL,
  category VARCHAR(50),
  quantity INT NOT NULL DEFAULT 0,
  location VARCHAR(100),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- Contoh data
INSERT INTO items (name, category, quantity, location) VALUES
  ('Arduino Uno', 'elektronik', 10, 'Lab 1'),
  ('Proyektor Epson', 'elektronik', 2, 'Ruang Dosen');
