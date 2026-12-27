// עזרים משותפים לכל העמודים
(function () {
  const cfg = window.TOY_CONFIG || {};
  window.isConfigured = function () {
    return cfg.SUPABASE_URL && cfg.SUPABASE_ANON_KEY && cfg.SUPABASE_ANON_KEY !== 'YOUR_ANON_KEY';
  };
  window.db = window.isConfigured()
    ? window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_ANON_KEY)
    : null;

  // בריחה מ־HTML — כל תוכן משתמש עובר כאן לפני הכנסה לדף
  window.esc = function (v) {
    return String(v ?? '').replace(/[&<>"']/g, c => ({
      '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'
    }[c]));
  };

  window.CATEGORIES = ['בובות', 'רכבים', 'משחקי קופסה', 'לגו ובנייה', 'אופניים ורכיבה', 'ספרים', 'אחר'];
  window.CONDITIONS = ['כמו חדש', 'טוב מאוד', 'טוב', 'עם סימני שימוש'];
  // הצעות מחיר התחלתיות לפי קטגוריה (שקלים) — רק הצעה, המוכר קובע
  window.PRICE_HINTS = {
    'בובות': 40, 'רכבים': 50, 'משחקי קופסה': 45, 'לגו ובנייה': 80,
    'אופניים ורכיבה': 150, 'ספרים': 25, 'אחר': 40
  };
  window.AGE_RANGES = [
    { label: '0–2', min: 0, max: 2 },
    { label: '3–5', min: 3, max: 5 },
    { label: '6–8', min: 6, max: 8 },
    { label: '9–12', min: 9, max: 12 },
    { label: '12+', min: 12, max: 99 }
  ];

  window.showConfigError = function (el) {
    if (el) el.innerHTML = '<div style="background:#fef3c7;border:1px solid #f59e0b;padding:16px;border-radius:14px">' +
      '⚠️ האפליקציה עוד לא מחוברת ל־Supabase. מלא את המפתח בקובץ <b>config.js</b> לפי ה־README.</div>';
  };

  window.ageLabel = function (t) {
    if (t.age_min == null) return '';
    return t.age_max >= 99 ? ('גיל ' + t.age_min + '+') : ('גיל ' + t.age_min + '–' + t.age_max);
  };
})();
