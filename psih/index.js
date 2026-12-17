const mysql = require('mysql2');
const express = require('express');
const path = require('path');
const fs = require('fs');

const app = express();
const port = Number(process.env.PORT || 3000);

app.disable('x-powered-by');
app.use(express.json({ limit: '1mb' }));

const getDbPassword = () => {
  const passwordFile = process.env.DB_PASSWORD_FILE;

  if (!passwordFile) {
    console.error('DB_PASSWORD_FILE is not configured.');
    process.exit(1);
  }

  try {
    return fs.readFileSync(passwordFile, 'utf8').trim();
  } catch (error) {
    console.error(`Unable to read DB password file: ${passwordFile}`);
    console.error(error.message);
    process.exit(1);
  }
};

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'db',
  user: process.env.DB_USER || 'appuser',
  database: process.env.DB_NAME || 'psihdispbaza',
  password: getDbPassword(),
  waitForConnections: true,
  connectionLimit: 10,
  queueLimit: 0,
  // MySQL 8 authenticates with caching_sha2_password. After a server restart its
  // auth cache is empty, so a non-TLS client must fetch the server's RSA public key.
  // mysql2 >= 3.x refuses that by default, which leaves /health/ready at 503 forever.
  // The DB is only reachable on the filial's private `internal: true` network, so the
  // key-substitution risk is limited to that network.
  allowPublicKeyRetrieval: true
});

// The API contract below is inherited legacy behavior. The containerization project
// keeps it compatible with the existing Angular build while tightening obvious input risks.
const COMMON_COLUMNS = [
  'medCard', 'codePacient', 'lastName', 'name', 'middleName', 'gender',
  'dateOfBirth', 'age', 'placeOfWork', 'address1', 'settlements', 'streetName',
  'street', 'streetNumber', 'apartament', 'firstTimeRegistered',
  'firstOffTheRegister', 'secondTimeRegistered', 'diagnosis', 'education',
  'studies', 'studiesWhere', 'studiesNumber', 'studiesClass', 'worked',
  'whoLivesWith', 'relationshipInformation', 'dynamicsDZ', 'registration',
  'removedFromTheRegister', 'diagnosisDate', 'disability', 'disabilityFirs',
  'srokInval', 'dinamics', 'benefitCategory', 'NotCapable',
  'recognizedAsIncompetent', 'guardianDetails', 'appns', 'appnp', 'ct', 'plot',
  'archive'
];

const TABLE_COLUMNS = {
  users: new Set(COMMON_COLUMNS.filter((column) => column !== 'archive')),
  archive: new Set(COMMON_COLUMNS)
};

const ALLOWED_TABLES = new Set(Object.keys(TABLE_COLUMNS));

// Columns are plain VARCHARs. Objects and arrays would be stringified by the driver
// (e.g. "[object Object]") or rejected by MySQL, so only scalar JSON values are accepted.
const isScalarValue = (value) =>
  value === null ||
  typeof value === 'string' ||
  typeof value === 'boolean' ||
  (typeof value === 'number' && Number.isFinite(value));

// Errors caused by client input, not by the server: report them as 400.
const CLIENT_DB_ERRORS = new Set([
  'ER_DATA_TOO_LONG',
  'ER_TRUNCATED_WRONG_VALUE',
  'ER_TRUNCATED_WRONG_VALUE_FOR_FIELD',
  'WARN_DATA_TRUNCATED'
]);
const dbErrorStatus = (error) => (CLIENT_DB_ERRORS.has(error.code) ? 400 : 500);

const sanitizePayload = (input, table) => {
  if (!input || typeof input !== 'object' || Array.isArray(input)) {
    return null;
  }

  const allowedColumns = TABLE_COLUMNS[table];
  if (!allowedColumns) return null;

  const sanitized = {};
  for (const [key, value] of Object.entries(input)) {
    if (!allowedColumns.has(key) || !isScalarValue(value)) {
      return null;
    }
    sanitized[key] = value;
  }

  return Object.keys(sanitized).length > 0 ? sanitized : null;
};

const parseId = (value) => {
  const id = Number(value);
  return Number.isSafeInteger(id) && id > 0 ? id : null;
};

app.get('/health/live', (_req, res) => {
  res.sendStatus(200);
});

app.get('/health/ready', (_req, res) => {
  pool.query('SELECT 1', (error) => {
    if (error) {
      return res.status(503).json({ status: 'not-ready' });
    }
    return res.status(200).json({ status: 'ready' });
  });
});

app.post('/add', (req, res) => {
  const data = sanitizePayload(req.body, 'users');
  if (!data) {
    return res.status(400).json({ success: false, error: 'Invalid payload' });
  }

  pool.query('INSERT INTO users SET ?', data, (error) => {
    if (error) {
      console.error('Insert failed:', error.message);
      return res.status(dbErrorStatus(error)).json({ success: false });
    }
    return res.json({ success: true });
  });
});

app.patch('/add', (req, res) => {
  const location = String(req.query.location || '');
  const id = parseId(req.query.id);
  const data = sanitizePayload(req.body, location);

  if (!ALLOWED_TABLES.has(location)) {
    return res.status(400).json({ success: false, error: 'Invalid table' });
  }
  if (!id) {
    return res.status(400).json({ success: false, error: 'Invalid id' });
  }
  if (!data) {
    return res.status(400).json({ success: false, error: 'Invalid payload' });
  }

  const fields = Object.keys(data).map((key) => `\`${key}\` = ?`).join(', ');
  const values = [...Object.values(data), id];
  const sql = `UPDATE \`${location}\` SET ${fields} WHERE id = ?`;

  pool.query(sql, values, (error, result) => {
    if (error) {
      console.error('Update failed:', error.message);
      return res.status(dbErrorStatus(error)).json({ success: false });
    }
    if (result.affectedRows === 0) {
      return res.status(404).json({ success: false, error: 'Not found' });
    }
    return res.json({ success: true });
  });
});

app.get('/archive', (_req, res) => {
  pool.query('SELECT * FROM archive', (error, results) => {
    if (error) {
      console.error('Archive query failed:', error.message);
      return res.status(500).json([]);
    }
    return res.json(results);
  });
});

app.get('/users', (_req, res) => {
  pool.query('SELECT * FROM users', (error, results) => {
    if (error) {
      console.error('Users query failed:', error.message);
      return res.status(500).json([]);
    }
    return res.json(results);
  });
});

app.delete('/users', (req, res) => {
  const location = String(req.query.location || '');
  const id = parseId(req.query.id);

  if (!ALLOWED_TABLES.has(location)) {
    return res.status(400).json({ message: 'FALSE', error: 'Invalid table' });
  }
  if (!id) {
    return res.status(400).json({ message: 'FALSE', error: 'Invalid id' });
  }

  const sql = `DELETE FROM \`${location}\` WHERE id = ?`;
  pool.query(sql, [id], (error, result) => {
    if (error) {
      console.error('Delete failed:', error.message);
      return res.status(500).json({ message: 'FALSE' });
    }
    if (result.affectedRows === 0) {
      return res.status(404).json({ message: 'FALSE', error: 'Not found' });
    }
    return res.json({ message: 'TRUE' });
  });
});

// Angular is a pre-built inherited frontend and is served by the same Node process.
app.use(express.static(path.join(__dirname, 'public')));
app.get('*', (_req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Last-resort error handler: never send stack traces or internal paths to clients.
// eslint-disable-next-line no-unused-vars
app.use((error, _req, res, _next) => {
  const status = Number.isInteger(error.status) && error.status >= 400 && error.status < 500
    ? error.status
    : 500;
  if (status === 500) {
    console.error('Unhandled request error:', error);
  }
  res.status(status).json({ success: false, error: status === 500 ? 'Internal error' : 'Bad request' });
});

const server = app.listen(port, () => {
  console.log(`Legacy API is listening on port ${port}`);
});

let shuttingDown = false;
const shutdown = (signal) => {
  if (shuttingDown) return;
  shuttingDown = true;
  console.log(`${signal} received, shutting down...`);

  const forceExit = setTimeout(() => {
    console.error('Graceful shutdown timed out.');
    process.exit(1);
  }, 10_000);
  forceExit.unref();

  server.close(() => {
    pool.end((error) => {
      if (error) {
        console.error('DB pool shutdown failed:', error.message);
        process.exitCode = 1;
      }
      clearTimeout(forceExit);
      process.exit();
    });
  });
};

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
