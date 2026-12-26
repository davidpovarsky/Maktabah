/* The extension receives only the content deliberately shared by Safari. */
var MaayanotSharePreprocessing = function () {};
MaayanotSharePreprocessing.prototype = {
    run: function (arguments) {
        var selected = window.getSelection();
        arguments.completionFunction({
            selection: selected ? selected.toString() : "",
            title: document.title || "",
            url: document.URL || ""
        });
    }
};
var ExtensionPreprocessingJS = new MaayanotSharePreprocessing();
