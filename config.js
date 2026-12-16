// Настройки на FullWeek. Попълни двете стойности от Supabase: Project Settings → API.
// Публичният ключ (anon / publishable key) е предвиден да стои в кода на сайта:
// данните се пазят от правилата за достъп в базата (supabase/schema.sql).
window.FW_CONFIG = {
  supabaseUrl: '',      // например 'https://abcdefgh.supabase.co'
  supabaseAnonKey: ''   // публичният ключ, започва с 'eyJ...' или 'sb_publishable_...'
};
