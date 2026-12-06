// Apply the theme before rendering the page, including full browser reloads.
(() => {
  let preference
  try {
    preference = window.localStorage.getItem("rubipticos-theme")
  } catch {
    // The system preference still works when browser storage is unavailable.
  }

  const dark = preference === "dark" ||
    (preference !== "light" && window.matchMedia("(prefers-color-scheme: dark)").matches)
  document.documentElement.dataset.theme = dark ? "dark" : "light"
  document.querySelector('meta[name="theme-color"]').content = dark ? "#19181c" : "#faf8f3"
})()
