// Kanethi connection settings. The anon key is a public, browser-safe key; access is
// limited by the database rules in setup.sql (only the emails you list can read or write).
window.KANETHI_CONFIG = {
  supabaseUrl: "",      // e.g. https://abcdefgh.supabase.co
  supabaseAnonKey: ""   // Project Settings → API → anon public key
};
