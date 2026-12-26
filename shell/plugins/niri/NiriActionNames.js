.import "../../commons/i18n/Translations.js" as I18n
function translated(name) {
    return I18n.tr(name, "NiriActions");
}

// Recognize only complete, known default commands; never infer an action from
// the bound key or a substring of an arbitrary shell script.
function commandName(expression) {
    const match = expression.trim().match(/^(spawn|spawn-sh)\s+((?:"(?:[^"\\]|\\.)*"\s*)+);?$/);
    if (!match)
        return "";
    let args;
    try {
        args = JSON.parse("[" + match[2].match(/"(?:[^"\\]|\\.)*"/g).join(",") + "]");
    } catch (error) {
        return "";
    }
    const commands = [
        { shell: "pkill orca || exec orca", argv: [], name: I18n.tr("Toggle screen reader", "NiriCommands") },
        { shell: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1+ -l 1.0", argv: ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "0.1+", "-l", "1.0"], name: I18n.tr("Increase volume", "NiriCommands") },
        { shell: "wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.1-", argv: ["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "0.1-"], name: I18n.tr("Decrease volume", "NiriCommands") },
        { shell: "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", argv: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], name: I18n.tr("Toggle audio mute", "NiriCommands") },
        { shell: "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", argv: ["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], name: I18n.tr("Toggle microphone mute", "NiriCommands") },
        { shell: "playerctl play-pause", argv: ["playerctl", "play-pause"], name: I18n.tr("Play/pause media", "NiriCommands") },
        { shell: "playerctl stop", argv: ["playerctl", "stop"], name: I18n.tr("Stop media", "NiriCommands") },
        { shell: "playerctl previous", argv: ["playerctl", "previous"], name: I18n.tr("Previous track", "NiriCommands") },
        { shell: "playerctl next", argv: ["playerctl", "next"], name: I18n.tr("Next track", "NiriCommands") },
        { shell: "brightnessctl --class=backlight set +10%", argv: ["brightnessctl", "--class=backlight", "set", "+10%"], name: I18n.tr("Increase screen brightness", "NiriCommands") },
        { shell: "brightnessctl --class=backlight set 10%-", argv: ["brightnessctl", "--class=backlight", "set", "10%-"], name: I18n.tr("Decrease screen brightness", "NiriCommands") },
    ];
    for (const command of commands) {
        if (match[1] === "spawn-sh" && args.length === 1 && args[0] === command.shell)
            return command.name;
        if (match[1] === "spawn" && command.argv.length && JSON.stringify(args) === JSON.stringify(command.argv))
            return command.name;
    }
    return "";
}
