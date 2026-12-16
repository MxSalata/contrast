// Sets the system's colour scheme before the first paint. Built from the page's early.ts.
(function () {
  try {
    var dark = window.matchMedia && matchMedia("(prefers-color-scheme: dark)").matches;
    document.documentElement.setAttribute("data-mantine-color-scheme", dark ? 'dark' : 'light');
  } catch (e) {
    /* no media queries: the style sheet follows the system by itself */
  }
})();
