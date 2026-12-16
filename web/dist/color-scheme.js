// Applies the stored colour scheme, contrast and palette before the first paint. Built from src/kit/theme/early.ts.
(function () {
  var root = document.documentElement;
  try {
    var stored = localStorage.getItem("mantine-color-scheme-value");
    var scheme =
      stored === 'light' || stored === 'dark'
        ? stored
        : window.matchMedia && matchMedia('(prefers-color-scheme: dark)').matches
          ? 'dark'
          : 'light';
    root.setAttribute('data-mantine-color-scheme', scheme);
  } catch (e) {
    /* storage unavailable: Mantine decides after boot */
  }
  try {
    var raw = localStorage.getItem("contrast.appearance");
    var state = (raw && JSON.parse(raw).state) || {};
    var setting = state.contrast || 'auto';
    var high =
      setting === 'high' ||
      (setting !== 'normal' && window.matchMedia && matchMedia('(prefers-contrast: more)').matches);
    root.setAttribute("data-kit-contrast", high ? 'high' : 'normal');
    // Stored as chosen; the styles apply it only to the light scheme at normal contrast.
    root.setAttribute("data-kit-palette", state.palette === 'pastel' ? 'pastel' : 'default');
  } catch (e) {
    /* same */
  }
})();
