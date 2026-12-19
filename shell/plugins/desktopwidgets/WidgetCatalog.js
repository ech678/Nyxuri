.pragma library

// Single source of truth for shell.desktopwidgets catalog, defaults, and
// schema-driven inspector options.
var CATEGORIES = [
    { id: "all", label: "All", icon: "apps" },
    { id: "time", label: "Time", icon: "schedule" },
    { id: "media", label: "Media", icon: "music_note" },
    { id: "system", label: "System", icon: "monitoring" },
    { id: "productivity", label: "Productivity", icon: "checklist" },
    { id: "decor", label: "Decor", icon: "palette" }
];

var ENTRIES = [
    {
        key: "clock",
        name: "Clock",
        icon: "schedule",
        description: "Cookie, digital, or pixel desktop clock",
        category: "time",
        allowMultiple: false,
        source: "widgets/clock/ClockWidget.qml",
        defaultSize: { width: 260, height: 260 },
        defaultConfig: {
            style: "cookie",
            showDate: true,
            useTwelveHour: false,
            cookieSides: 14,
            constantlyRotate: false,
            dialNumberStyle: "full",
            hourHandStyle: "fill",
            minuteHandStyle: "medium",
            secondHandStyle: "dot",
            dateStyle: "bubble",
            hourMarks: false,
            timeIndicators: true,
            digitalVertical: false,
            pixelOrientation: "vertical",
            quoteEnabled: false,
            quoteText: ""
        },
        options: [
            {
                key: "style",
                type: "select",
                title: "Style",
                options: [
                    { value: "cookie", label: "Cookie" },
                    { value: "digital", label: "Digital" },
                    { value: "pixel", label: "Pixel" }
                ]
            },
            { key: "showDate", type: "switch", title: "Show date" },
            { key: "useTwelveHour", type: "switch", title: "12-hour format" },
            { key: "cookieSides", type: "spin", title: "Cookie sides", min: 6, max: 24, step: 1, when: { key: "style", eq: "cookie" } },
            { key: "constantlyRotate", type: "switch", title: "Rotate cookie", when: { key: "style", eq: "cookie" } },
            { key: "hourMarks", type: "switch", title: "Hour marks", when: { key: "style", eq: "cookie" } },
            { key: "timeIndicators", type: "switch", title: "Time indicators", when: { key: "style", eq: "cookie" } },
            {
                key: "dialNumberStyle",
                type: "select",
                title: "Dial numbers",
                when: { key: "style", eq: "cookie" },
                options: [
                    { value: "full", label: "Full" },
                    { value: "numbers", label: "Numbers" },
                    { value: "dots", label: "Dots" },
                    { value: "none", label: "None" }
                ]
            },
            {
                key: "hourHandStyle",
                type: "select",
                title: "Hour hand",
                when: { key: "style", eq: "cookie" },
                options: [
                    { value: "fill", label: "Fill" },
                    { value: "classic", label: "Classic" },
                    { value: "hollow", label: "Hollow" },
                    { value: "hide", label: "Hide" }
                ]
            },
            {
                key: "minuteHandStyle",
                type: "select",
                title: "Minute hand",
                when: { key: "style", eq: "cookie" },
                options: [
                    { value: "medium", label: "Medium" },
                    { value: "thin", label: "Thin" },
                    { value: "bold", label: "Bold" },
                    { value: "classic", label: "Classic" },
                    { value: "hide", label: "Hide" }
                ]
            },
            {
                key: "secondHandStyle",
                type: "select",
                title: "Second hand",
                when: { key: "style", eq: "cookie" },
                options: [
                    { value: "dot", label: "Dot" },
                    { value: "line", label: "Line" },
                    { value: "classic", label: "Classic" },
                    { value: "hide", label: "Hide" }
                ]
            },
            {
                key: "dateStyle",
                type: "select",
                title: "Date badge",
                when: { key: "style", eq: "cookie" },
                options: [
                    { value: "bubble", label: "Bubble" },
                    { value: "rect", label: "Rectangle" },
                    { value: "border", label: "Border" },
                    { value: "hide", label: "Hide" }
                ]
            },
            { key: "digitalVertical", type: "switch", title: "Vertical layout", when: { key: "style", eq: "digital" } },
            {
                key: "pixelOrientation",
                type: "select",
                title: "Orientation",
                when: { key: "style", eq: "pixel" },
                options: [
                    { value: "vertical", label: "Vertical" },
                    { value: "horizontal", label: "Horizontal" }
                ]
            },
            { key: "quoteEnabled", type: "switch", title: "Show quote" },
            { key: "quoteText", type: "text", title: "Quote text", placeholder: "Stay calm and build.", when: { key: "quoteEnabled", eq: true } }
        ]
    },
    {
        key: "calendar",
        name: "Calendar",
        icon: "calendar_month",
        description: "Monthly calendar card with today highlight",
        category: "time",
        allowMultiple: false,
        source: "widgets/calendar/CalendarWidget.qml",
        defaultSize: { width: 276, height: 268 },
        defaultConfig: {
            sizeMode: "2x2"
        },
        options: [
            {
                key: "sizeMode",
                type: "select",
                title: "Size mode",
                options: [
                    { value: "1x1", label: "Compact (1×1)" },
                    { value: "2x2", label: "Standard (2×2)" }
                ]
            }
        ]
    },
    {
        key: "worldClock",
        name: "World Clock",
        icon: "public",
        description: "Compare multiple timezones at a glance",
        category: "time",
        allowMultiple: false,
        source: "widgets/worldclock/WorldClockWidget.qml",
        defaultSize: { width: 276, height: 252 },
        defaultConfig: {
            timezonesText: "Asia/Shanghai, Asia/Tokyo, Europe/London, America/New_York",
            clockCount: 4,
            vertical: false
        },
        options: [
            { key: "clockCount", type: "spin", title: "Clock count", min: 1, max: 4, step: 1 },
            { key: "vertical", type: "switch", title: "Vertical stack" },
            { key: "timezonesText", type: "text", title: "Timezones (comma-separated)" }
        ]
    },
    {
        key: "weather",
        name: "Weather",
        icon: "partly_cloudy_day",
        description: "Live weather and forecast from WeatherService",
        category: "time",
        allowMultiple: false,
        source: "widgets/weather/WeatherWidget.qml",
        defaultSize: { width: 276, height: 156 },
        defaultConfig: {
            sizeMode: "1x2"
        },
        options: [
            {
                key: "sizeMode",
                type: "select",
                title: "Layout",
                options: [
                    { value: "1x1", label: "Compact" },
                    { value: "1x2", label: "Wide" },
                    { value: "2x2", label: "Forecast" }
                ]
            }
        ]
    },
    {
        key: "media",
        name: "Media",
        icon: "music_note",
        description: "Now playing controls, artwork, and synced lyrics",
        category: "media",
        allowMultiple: false,
        source: "widgets/media/MediaWidget.qml",
        defaultSize: { width: 320, height: 164 },
        defaultConfig: {
            showLyrics: true,
            showProgress: true
        },
        options: [
            { key: "showLyrics", type: "switch", title: "Show lyrics" },
            { key: "showProgress", type: "switch", title: "Show progress bar" }
        ]
    },
    {
        key: "visualizer",
        name: "Visualizer",
        icon: "graphic_eq",
        description: "Reactive audio spectrum powered by cava",
        category: "media",
        allowMultiple: false,
        source: "widgets/visualizer/VisualizerWidget.qml",
        defaultSize: { width: 420, height: 180 },
        defaultConfig: {
            style: "bars",
            sensitivity: 1.0,
            bandHeight: 180,
            ringSize: 280,
            colorSource: "theme"
        },
        options: [
            {
                key: "style",
                type: "select",
                title: "Style",
                options: [
                    { value: "bars", label: "Bars" },
                    { value: "mirror", label: "Mirror shader" },
                    { value: "aurora", label: "Aurora shader" },
                    { value: "ring", label: "Ring shader" },
                    { value: "dots", label: "Dots shader" }
                ]
            },
            {
                key: "colorSource",
                type: "select",
                title: "Color source",
                options: [
                    { value: "theme", label: "Theme" },
                    { value: "cover", label: "Cover art" }
                ]
            },
            { key: "sensitivity", type: "slider", title: "Sensitivity", min: 0.4, max: 2.5, step: 0.1 },
            { key: "bandHeight", type: "spin", title: "Height", min: 80, max: 420, step: 10 },
            { key: "ringSize", type: "spin", title: "Ring size", min: 160, max: 520, step: 20, when: { key: "style", eq: "ring" } }
        ]
    },
    {
        key: "resources",
        name: "Resources",
        icon: "monitor_heart",
        description: "CPU, memory, disk, and battery gauges",
        category: "system",
        allowMultiple: false,
        source: "widgets/resources/ResourcesWidget.qml",
        defaultSize: { width: 276, height: 148 },
        defaultConfig: {
            vertical: false
        },
        options: [
            { key: "vertical", type: "switch", title: "Vertical layout" }
        ]
    },
    {
        key: "userCard",
        name: "User Card",
        icon: "person",
        description: "Profile avatar, host info, uptime, and greeting",
        category: "system",
        allowMultiple: false,
        source: "widgets/usercard/UserCardWidget.qml",
        defaultSize: { width: 276, height: 184 },
        defaultConfig: {
            showWeather: true,
            showUptime: true
        },
        options: [
            { key: "showWeather", type: "switch", title: "Show weather pill" },
            { key: "showUptime", type: "switch", title: "Show uptime" }
        ]
    },
    {
        key: "timers",
        name: "Timers",
        icon: "timer",
        description: "Pomodoro and stopwatch quick cards",
        category: "productivity",
        allowMultiple: false,
        source: "widgets/timers/TimerWidget.qml",
        defaultSize: { width: 320, height: 128 },
        defaultConfig: {
            vertical: false
        },
        options: [
            { key: "vertical", type: "switch", title: "Vertical layout" }
        ]
    },
    {
        key: "notes",
        name: "Notes",
        icon: "note_stack_add",
        description: "Quick desktop scratchpad persisted locally",
        category: "productivity",
        allowMultiple: false,
        source: "widgets/notes/NotesWidget.qml",
        defaultSize: { width: 276, height: 252 },
        defaultConfig: {},
        options: []
    },
    {
        key: "todo",
        name: "To-Do",
        icon: "add_task",
        description: "Synced task list shared with the sidebar",
        category: "productivity",
        allowMultiple: false,
        source: "widgets/todo/TodoWidget.qml",
        defaultSize: { width: 276, height: 252 },
        defaultConfig: {},
        options: []
    },
    {
        key: "customText",
        name: "Custom Text",
        icon: "title",
        description: "Pin a short note, motto, or label on the desktop",
        category: "decor",
        allowMultiple: true,
        source: "widgets/customtext/CustomTextWidget.qml",
        defaultSize: { width: 260, height: 96 },
        defaultConfig: {
            text: "Nyxuri",
            align: "center",
            sizeToken: "displaySmall",
            bold: false,
            italic: false,
            colorRole: "onSurface",
            useCard: false
        },
        options: [
            { key: "text", type: "text", title: "Text" },
            {
                key: "sizeToken",
                type: "select",
                title: "Size",
                options: [
                    { value: "titleLarge", label: "Title" },
                    { value: "headlineMedium", label: "Headline" },
                    { value: "displaySmall", label: "Display S" },
                    { value: "displayMedium", label: "Display M" },
                    { value: "displayLarge", label: "Display L" }
                ]
            },
            {
                key: "align",
                type: "select",
                title: "Alignment",
                options: [
                    { value: "left", label: "Left" },
                    { value: "center", label: "Center" },
                    { value: "right", label: "Right" }
                ]
            },
            {
                key: "colorRole",
                type: "select",
                title: "Color role",
                options: [
                    { value: "onSurface", label: "On surface" },
                    { value: "primary", label: "Primary" },
                    { value: "secondary", label: "Secondary" },
                    { value: "tertiary", label: "Tertiary" }
                ]
            },
            { key: "bold", type: "switch", title: "Bold" },
            { key: "italic", type: "switch", title: "Italic" },
            { key: "useCard", type: "switch", title: "Show card frame" }
        ]
    },
    {
        key: "customImage",
        name: "Custom Image",
        icon: "image",
        description: "Frame a local image in a Material shape",
        category: "decor",
        allowMultiple: true,
        source: "widgets/images/CustomImage.qml",
        defaultSize: { width: 200, height: 200 },
        defaultConfig: {
            path: "",
            shape: "Cookie4Sided",
            size: 200
        },
        options: [
            { key: "path", type: "file", title: "Image path" },
            {
                key: "shape",
                type: "select",
                title: "Mask shape",
                options: [
                    { value: "Circle", label: "Circle" },
                    { value: "Square", label: "Rounded square" },
                    { value: "Cookie4Sided", label: "Cookie 4" },
                    { value: "Cookie6Sided", label: "Cookie 6" },
                    { value: "Cookie9Sided", label: "Cookie 9" },
                    { value: "Clover4Leaf", label: "Clover" },
                    { value: "Pill", label: "Pill" },
                    { value: "Pentagon", label: "Pentagon" }
                ]
            },
            { key: "size", type: "slider", title: "Size", min: 96, max: 420, step: 4 }
        ]
    },
    {
        key: "sticker",
        name: "Sticker",
        icon: "sticker",
        description: "Place rotatable transparent PNG/WEBP stickers",
        category: "decor",
        allowMultiple: true,
        source: "widgets/images/StickerWidget.qml",
        defaultSize: { width: 180, height: 180 },
        defaultConfig: {
            path: "",
            size: 180,
            rotation: 0
        },
        options: [
            { key: "path", type: "file", title: "Sticker image" },
            { key: "size", type: "slider", title: "Size", min: 64, max: 420, step: 4 },
            { key: "rotation", type: "slider", title: "Rotation", min: -180, max: 180, step: 1 }
        ]
    }
];

function all() {
    return ENTRIES.slice();
}

function byKey(key) {
    const k = String(key || "");
    for (let i = 0; i < ENTRIES.length; ++i) {
        if (ENTRIES[i].key === k)
            return ENTRIES[i];
    }
    return null;
}

function cloneObj(obj) {
    try {
        return JSON.parse(JSON.stringify(obj === undefined || obj === null ? {} : obj));
    } catch (e) {
        return {};
    }
}

function defaultConfigFor(key) {
    const entry = byKey(key);
    return entry ? cloneObj(entry.defaultConfig) : {};
}

function filtered(category, query) {
    const cat = String(category || "all");
    const q = String(query || "").trim().toLowerCase();
    return ENTRIES.filter(function (entry) {
        if (cat !== "all" && entry.category !== cat)
            return false;
        if (q.length === 0)
            return true;
        return entry.name.toLowerCase().indexOf(q) !== -1
            || entry.description.toLowerCase().indexOf(q) !== -1
            || entry.key.toLowerCase().indexOf(q) !== -1;
    });
}
