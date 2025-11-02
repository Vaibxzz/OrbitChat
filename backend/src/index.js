import express from 'express';
import cors from 'cors';
import morgan from 'morgan';
import admin from 'firebase-admin';
import jwt from 'jsonwebtoken';

// Use application default credentials (Cloud Run) or GOOGLE_APPLICATION_CREDENTIALS locally
if (!admin.apps.length) {
  admin.initializeApp();
}

const db = admin.firestore();
const app = express();
app.use(cors());
app.use(express.json());
app.use(morgan('dev'));

const PORT = process.env.PORT || 8080;
const JWT_SECRET = process.env.JWT_SECRET || 'dev-secret-change-me';

// Auth middleware: verifies Firebase ID token from client and issues server JWT
async function verifyFirebaseToken(req, res, next) {
  const authHeader = req.headers.authorization || '';
  const token = authHeader.startsWith('Bearer ') ? authHeader.slice(7) : null;
  if (!token) return res.status(401).json({ error: 'Missing Bearer token' });
  try {
    const decoded = await admin.auth().verifyIdToken(token);
    req.firebaseUid = decoded.uid;
    req.phoneNumber = decoded.phone_number || null;
    next();
  } catch (e) {
    return res.status(401).json({ error: 'Invalid Firebase token' });
  }
}

function verifyServerJwt(req, res, next) {
  const authHeader = req.headers.authorization || '';
  const token = authHeader.startsWith('Session ') ? authHeader.slice(8) : null;
  if (!token) return res.status(401).json({ error: 'Missing Session token' });
  try {
    const payload = jwt.verify(token, JWT_SECRET);
    req.uid = payload.uid;
    next();
  } catch (e) {
    return res.status(401).json({ error: 'Invalid session' });
  }
}

// Issue a server session after Firebase phone auth on client
app.post('/auth/session', verifyFirebaseToken, async (req, res) => {
  const uid = req.firebaseUid;
  const token = jwt.sign({ uid }, JWT_SECRET, { expiresIn: '30d' });
  return res.json({ token });
});

// Create or update user profile
app.post('/users', verifyServerJwt, async (req, res) => {
  const uid = req.uid;
  const { username, phone } = req.body;
  if (!username || !phone) return res.status(400).json({ error: 'username and phone required' });
  await db.collection('users').doc(uid).set({ username, phone }, { merge: true });
  return res.json({ ok: true });
});

// Get current user profile
app.get('/users/me', verifyServerJwt, async (req, res) => {
  const uid = req.uid;
  const snap = await db.collection('users').doc(uid).get();
  return res.json({ user: snap.exists ? snap.data() : null });
});

// Upload public key
app.post('/keys/public', verifyServerJwt, async (req, res) => {
  const uid = req.uid;
  const { publicKeyPem } = req.body;
  if (!publicKeyPem) return res.status(400).json({ error: 'publicKeyPem required' });
  await db.collection('users').doc(uid).set({ publicKeyPem }, { merge: true });
  return res.json({ ok: true });
});

// Lookup public key by username
app.get('/keys/public', verifyServerJwt, async (req, res) => {
  const { username } = req.query;
  if (!username) return res.status(400).json({ error: 'username required' });
  const q = await db.collection('users').where('username', '==', String(username)).limit(1).get();
  if (q.empty) return res.json({ publicKeyPem: null });
  return res.json({ publicKeyPem: q.docs[0].data().publicKeyPem || null });
});

// Send encrypted message
app.post('/messages', verifyServerJwt, async (req, res) => {
  const fromUid = req.uid;
  const { toUsername, encryptedMessageBase64, encryptedAesKeyBase64, ivBase64 } = req.body;
  if (!toUsername || !encryptedMessageBase64 || !encryptedAesKeyBase64 || !ivBase64) {
    return res.status(400).json({ error: 'missing fields' });
  }
  const q = await db.collection('users').where('username', '==', toUsername).limit(1).get();
  if (q.empty) return res.status(404).json({ error: 'recipient not found' });
  const toUid = q.docs[0].id;
  const toData = q.docs[0].data();
  if (!toData.publicKeyPem) {
    return res.status(409).json({ error: 'recipient has no public key' });
  }

  const threadId = [fromUid, toUid].sort().join('_');
  const msg = {
    fromUid,
    toUid,
    encryptedMessageBase64,
    encryptedAesKeyBase64,
    ivBase64,
    ts: admin.firestore.FieldValue.serverTimestamp(),
  };
  await db.collection('threads').doc(threadId).collection('messages').add(msg);
  return res.json({ ok: true });
});

// Receive messages for a peer username (pull model)
app.get('/messages', verifyServerJwt, async (req, res) => {
  const fromUid = req.uid;
  const { peerUsername, limit = 50 } = req.query;
  if (!peerUsername) return res.status(400).json({ error: 'peerUsername required' });
  const q = await db.collection('users').where('username', '==', String(peerUsername)).limit(1).get();
  if (q.empty) return res.json({ messages: [] });
  const toUid = q.docs[0].id;
  const threadId = [fromUid, toUid].sort().join('_');
  const snap = await db
    .collection('threads').doc(threadId)
    .collection('messages')
    .orderBy('ts', 'desc').limit(Number(limit))
    .get();
  const messages = snap.docs.map(d => ({ id: d.id, ...d.data() }));
  return res.json({ messages });
});

// Contacts lookup: returns which numbers are registered (by phone)
app.post('/contacts/lookup', verifyServerJwt, async (req, res) => {
  const { numbers } = req.body;
  if (!Array.isArray(numbers) || numbers.length === 0) {
    return res.status(400).json({ error: 'numbers array required' });
  }
  // naive batching, up to 50 numbers
  const trimmed = numbers.map(n => String(n).trim()).filter(Boolean).slice(0, 50);
  const results = [];
  // Firestore does not support large IN queries over 30 in one go, split if needed
  const chunkSize = 10;
  for (let i = 0; i < trimmed.length; i += chunkSize) {
    const chunk = trimmed.slice(i, i + chunkSize);
    const qs = await db.collection('users').where('phone', 'in', chunk).get();
    qs.forEach(d => {
      const u = d.data();
      results.push({ phone: u.phone, username: u.username || null });
    });
  }
  return res.json({ registered: results });
});

app.get('/healthz', (req, res) => res.send('ok'));

app.listen(PORT, () => {
  console.log(`API listening on :${PORT}`);
});


