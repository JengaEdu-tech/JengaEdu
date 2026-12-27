'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const root = path.resolve(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');

test('V10 keeps the configured Supabase project and offline-first save flow', () => {
  const app = read('app.js');
  assert.match(app, /https:\/\/jtroizfsybwhjqyhvdyd\.supabase\.co/);
  assert.match(app, /async function save\(\)/);
  assert.match(app, /persistOfflineSnapshot\(\)/);
  assert.match(app, /cloudSave\(false\)/);
});

test('V10 premium stylesheet is linked and cached by the V10 service worker', () => {
  const html = read('workspace.html');
  const sw = read('sw.js');
  assert.match(html, /jengaedu-v10-premium\.css\?v=20261226-v10-premium/);
  assert.match(sw, /jengaedu-shell-v10/);
  assert.match(sw, /\.\/jengaedu-v10-premium\.css/);
});

test('V10 retains the tenant isolation and library clearance migrations', () => {
  const dir = path.join(root, 'supabase', 'migrations');
  const files = fs.readdirSync(dir);
  assert.ok(files.some(x => x.startsWith('202612240002_harden_school_state_tenant_rls')));
  assert.ok(files.some(x => x.startsWith('202612250004_library_clearance_for_leaving_certificates')));
});

test('all local references in HTML pages resolve to files', () => {
  const htmlFiles = [];
  function walk(dir) {
    for (const entry of fs.readdirSync(dir, {withFileTypes:true})) {
      if (['.git','node_modules'].includes(entry.name)) continue;
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.isFile() && entry.name.endsWith('.html')) htmlFiles.push(full);
    }
  }
  walk(root);
  const missing = [];
  for (const file of htmlFiles) {
    const html = fs.readFileSync(file, 'utf8');
    const re = /\b(?:src|href)\s*=\s*(["'])(.*?)\1/gi;
    let match;
    while ((match = re.exec(html))) {
      const ref = match[2].split(/[?#]/)[0];
      if (!ref || ref.includes('${') || ref.includes('+safe(') || /^(?:https?:|mailto:|tel:|data:|#|javascript:)/i.test(ref)) continue;
      const resolved = path.resolve(path.dirname(file), ref);
      if (!resolved.startsWith(root + path.sep) && resolved !== root) continue;
      if (!fs.existsSync(resolved)) missing.push(`${path.relative(root,file)} -> ${ref}`);
    }
  }
  assert.deepEqual(missing, []);
});


test('V10.1 exposes transport and trips in the school workspace', () => {
  const html = read('workspace.html');
  const app = read('app.js');
  assert.match(html, /data-page="TransportManagement"/);
  assert.match(app, /async function TransportManagement\(\)/);
  assert.match(app, /async function createSchoolTrip\(\)/);
  assert.match(app, /async function shareTripLocation\(id\)/);
});

test('V10.1 includes parent payment submission and server-side verification', () => {
  const app = read('app.js');
  const sql = read('supabase/migrations/202612260001_transport_trips_parent_payments.sql');
  assert.match(app, /async function submitParentPayment\(/);
  assert.match(app, /async function verifyParentPayment\(/);
  assert.match(app, /printParentPaymentReceipt\(/);
  assert.match(sql, /create or replace function public\.submit_parent_payment/);
  assert.match(sql, /create or replace function public\.confirm_parent_payment/);
  assert.match(sql, /pending_verification/);
  assert.match(sql, /unique\(school_id,mpesa_code\)/);
});
