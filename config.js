// Public settings for Dela notan.
//
// These values are meant to be public: they only say WHICH Supabase project the page
// talks to. What a visitor may do is decided by the family login and the access rules
// in supabase/schema.sql.
//
// NEVER put the Claude API key (sk-ant-...) or the Supabase "secret"/"service_role"
// key in this file or anywhere else in the repository.
window.NOTAN_CONFIG = {
  supabaseUrl: "https://nvnkrjjegsycgdjizaxd.supabase.co",   // Supabase > Project Settings > API > Project URL, e.g. https://abcdefgh.supabase.co
  supabaseKey: "sb_publishable_edhhVDvVu7GtsTDSRk93fQ_4FuLUnql",   // the "publishable" key (older projects call it "anon public")
  familyEmail: "",   // optional: the shared login's e-mail, so phones only ask for the code. Leave empty to keep it out of the public repository.
};
