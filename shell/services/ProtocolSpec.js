.pragma library

// GENERATED FROM nyxuri/deploy/protocol_spec.json — do not edit by hand.
// Regenerate with: python3 -m nyxuri.deploy.protocol_spec --sync

var SPEC = {
  "shared": {
    "sidebarBuiltinVocabulary": [
      "audio",
      "bluetooth",
      "controlcenter",
      "dashboard",
      "drawer",
      "idle",
      "info",
      "left",
      "microphone",
      "network",
      "night",
      "quicksettings",
      "right",
      "settings",
      "weather"
    ]
  },
  "manifest": {
    "schemaVersion": 1,
    "kindConfig": "config",
    "kindBarWidget": "bar-widget",
    "kindSidebar": "sidebar",
    "kinds": [
      "config",
      "edge",
      "overlay",
      "drawer",
      "surface:desktop",
      "popup:notification",
      "service",
      "bar-widget",
      "sidebar"
    ],
    "morphologyRuntime": "runtime",
    "morphologyMerge": "merge",
    "morphologyHookOnly": "hook-only",
    "morphologyAtomic": "atomic",
    "morphologyKeys": [
      "merge",
      "hook-only",
      "atomic"
    ],
    "supportTiers": [
      "official",
      "community",
      "experimental"
    ],
    "repoMetaNames": [
      ".git",
      ".github",
      "__pycache__",
      "hooks",
      "manifest.toml"
    ],
    "descriptionLangs": [
      "zh",
      "en"
    ],
    "topKeys": [
      "schemaVersion",
      "id",
      "kinds",
      "label",
      "order",
      "morphology",
      "support",
      "description",
      "target",
      "payload",
      "packages",
      "packages_aur",
      "packages_flatpak",
      "preserve",
      "preserve_values",
      "chmod",
      "category",
      "optional",
      "post_install",
      "post_remove",
      "dependencies",
      "privilege",
      "forms",
      "entryPoints",
      "settings",
      "actions",
      "barWidget",
      "barWidgets",
      "sidebar",
      "sidebars",
      "service",
      "compositor",
      "tools"
    ],
    "retiredKeys": {
      "deploy": "retired and must be removed (executed with the optional-apps supply surface)",
      "detect": "retired and must be removed (executed with the optional-apps supply surface)",
      "runtime": "retired: the form is now declared by kinds (ui kinds = state form)",
      "merge": "retired: use morphology = \"merge\""
    },
    "patterns": {
      "id": "[a-zA-Z0-9][a-zA-Z0-9.:-]*",
      "barWidgetDefaultKey": "^[A-Za-z][A-Za-z0-9]*$",
      "sidebarAlias": "^[a-z0-9][a-z0-9._-]*$",
      "qmlProperty": "^[a-z_][A-Za-z0-9_]*$",
      "compositorEnv": "^[A-Za-z_][A-Za-z0-9_]*$"
    },
    "settings": {
      "entryKeys": [
        "id",
        "title",
        "context",
        "icon",
        "source",
        "controls",
        "description",
        "aliases",
        "group",
        "order",
        "route"
      ],
      "controlTypes": [
        "switch",
        "select",
        "slider",
        "spin",
        "text"
      ],
      "controlKeys": [
        "key",
        "type",
        "title",
        "description",
        "icon",
        "default",
        "options",
        "min",
        "max",
        "step"
      ],
      "controlOptionKeys": [
        "value",
        "label",
        "icon"
      ],
      "actionKeys": [
        "id",
        "target",
        "method",
        "args",
        "confirmation",
        "availability",
        "search"
      ],
      "actionSearchKeys": [
        "title",
        "description",
        "context",
        "icon",
        "aliases"
      ],
      "confirmations": [
        "none",
        "power-menu"
      ],
      "availability": [
        "always",
        "awww",
        "nyxuri-wallpaper",
        "wallpaper-idle",
        "island",
        "keyboard-lock"
      ]
    },
    "barWidget": {
      "keys": [
        "icon",
        "options",
        "orientations",
        "verticalMode",
        "defaults",
        "materialPill",
        "palette"
      ],
      "itemKeys": [
        "id",
        "icon",
        "entry",
        "options",
        "orientations",
        "verticalMode",
        "defaults",
        "singleton",
        "materialPill",
        "palette"
      ],
      "orientations": [
        "horizontal",
        "vertical"
      ],
      "verticalModes": [
        "stack",
        "rotate",
        "iconPopup"
      ],
      "palettes": [
        "default",
        "primary",
        "secondary",
        "tertiary"
      ],
      "defaults": {
        "materialPill": true,
        "palette": "default",
        "orientations": [
          "horizontal"
        ],
        "singleton": false
      }
    },
    "sidebar": {
      "keys": [
        "id",
        "icon",
        "side",
        "aliases",
        "width"
      ],
      "itemKeys": [
        "id",
        "icon",
        "side",
        "aliases",
        "width",
        "entry"
      ],
      "sides": [
        "left",
        "right"
      ],
      "widthMin": 280,
      "widthMax": 720,
      "defaultWidth": 420
    },
    "service": {
      "keys": [
        "readyProperty",
        "errorProperty",
        "healthTimeoutMs",
        "restart",
        "maxRestarts",
        "backoffMs"
      ],
      "restarts": [
        "none",
        "on-error"
      ],
      "defaults": {
        "readyProperty": "serviceReady",
        "errorProperty": "serviceError",
        "healthTimeoutMs": 5000,
        "restart": "on-error",
        "maxRestarts": 3,
        "backoffMs": 0
      },
      "bounds": {
        "healthTimeoutMs": [
          500,
          60000
        ],
        "maxRestarts": [
          1,
          10
        ],
        "backoffMs": [
          0,
          60000
        ]
      }
    },
    "compositor": {
      "category": "compositor",
      "keys": [
        "session",
        "outputs_cmd",
        "main",
        "start_cmd",
        "capabilities"
      ],
      "ruleKeys": [
        "desktop",
        "env",
        "priority"
      ],
      "capabilities": [
        "super-key-a11y"
      ]
    },
    "tools": {
      "actions": [
        "launcher",
        "translate",
        "wallpaper-picker"
      ],
      "keys": [
        "id",
        "action",
        "entry",
        "args",
        "label",
        "description"
      ]
    }
  },
  "hostContract": {
    "firstPartyDomains": [
      "bar",
      "clipboard",
      "desktopcards",
      "dock",
      "launcher",
      "lock",
      "niri",
      "notifications",
      "power",
      "regionselector",
      "settings",
      "sidebars",
      "umbriel",
      "wallpaper"
    ],
    "reservedPluginPrefixes": [
      "shell.",
      "nyxuri."
    ],
    "reservedBarWidgetIds": [
      "capsuleGroup",
      "island"
    ],
    "reservedActionTargets": [
      "bar",
      "bluetoothPairing",
      "clipboard",
      "control-center",
      "desktopcards",
      "dock",
      "dockToPanel",
      "idle",
      "island",
      "launcher",
      "lock",
      "lyrics",
      "niri",
      "notifications",
      "plugin",
      "power",
      "power-menu",
      "recording",
      "regionselector",
      "settings",
      "shell",
      "shortcut-map",
      "sidebar",
      "sidebars",
      "spotlight",
      "super-key",
      "theme",
      "timer",
      "umbriel",
      "unit",
      "updates",
      "wallpaper"
    ],
    "claimKeys": [
      "pluginIds",
      "domains",
      "settingsIds",
      "aliases",
      "actionIds",
      "targets",
      "toolActions",
      "barWidgetIds",
      "sidebarIds",
      "sidebarAliases",
      "dependencies"
    ],
    "recordKeys": [
      "id",
      "settingsRoutes",
      "settingsAnchors",
      "settings",
      "actions",
      "tools",
      "domain",
      "barWidgets",
      "barWidget",
      "sidebar",
      "sidebars",
      "dependencies"
    ],
    "invalidHandlerTargets": [
      "__proto__",
      "constructor",
      "prototype"
    ],
    "handlerScan": {
      "suffixes": [
        ".qml",
        ".js"
      ],
      "maxFileBytes": 2097152,
      "maxTotalBytes": 8388608,
      "skipDirs": [
        ".git",
        ".github",
        "__pycache__"
      ]
    }
  }
};
