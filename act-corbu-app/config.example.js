// Copiază acest fișier ca „config.js” și completează cele două valori din Supabase:
// Project Settings → API → Project URL și anon public key.
// Cheia „anon” e făcută să fie publică; datele sunt protejate de regulile din schema.sql.
window.ACT_CONFIG = {
  supabaseUrl: 'https://XXXXXXXX.supabase.co',
  supabaseKey: 'eyJhbGciOi...',
  // Conturile folosesc nume de utilizator; în spate, Supabase le vede ca adrese de forma
  // nume@acest-domeniu. Nu se trimit e-mailuri. Nu schimba domeniul după ce există conturi.
  emailDomain: 'membri.actcorbu.ro'
};
