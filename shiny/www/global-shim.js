// plotly's typedarray.js refers to GLOBAL.WebModule before drawing a plot.
// Provide that binding before the library runs so the console stays quiet.
(function () {
  var root = window;
  if (typeof root.GLOBAL === "undefined") {
    root.GLOBAL = root;
  }
  if (!root.GLOBAL.WebModule) {
    root.GLOBAL.WebModule = {};
  }
  if (typeof root.GLOBAL.WebModule.exports !== "function") {
    root.GLOBAL.WebModule.exports = function (name, factory) {
      try {
        return typeof factory === "function" ? factory(root, undefined, false) : undefined;
      } catch (e) {
        return undefined;
      }
    };
  }
})();
