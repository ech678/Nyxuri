import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.services
import qs.services.media
import qs.ui
import qs.commons.i18n
import "../../../commons/MediaPlayerFilter.js" as MediaPlayerFilter
import qs.ui.preferences

// Shared bar-domain MPRIS player filter editor ([bar.media]): consumed by
// MediaOptions, IslandOptions, and IslandPage so blocking a player applies
// consistently across both the bar media widget and the island media face.
ColumnLayout {
    id: root

    property bool embeddedInCollapsible: false

    spacing: M3Tokens.dp(2)

    readonly property bool hasActiveFilter: PersonalizationConfig.barMediaBlockBrowsers || PersonalizationConfig.barMediaBlockedPlayers.length > 0

    function addRule(rawRule) {
        const trimmed = String(rawRule || "").trim();
        if (trimmed.length === 0)
            return;
        const current = PersonalizationConfig.barMediaBlockedPlayers.slice();
        current.push(trimmed);
        PersonalizationConfig.setBarMediaBlockedPlayers(current);
    }

    function removeRule(ruleText) {
        const target = String(ruleText || "").trim().toLowerCase();
        const next = PersonalizationConfig.barMediaBlockedPlayers.filter(item => String(item || "").trim().toLowerCase() !== target);
        PersonalizationConfig.setBarMediaBlockedPlayers(next);
    }

    function removeMatchingRules(player) {
        if (!player)
            return;
        const next = PersonalizationConfig.barMediaBlockedPlayers.filter(rule => !MediaPlayerFilter.matchesRule(player, rule));
        PersonalizationConfig.setBarMediaBlockedPlayers(next);
    }

    function resetFilters() {
        PersonalizationConfig.setBarMediaBlockBrowsers(false);
        PersonalizationConfig.setBarMediaBlockedPlayers([]);
    }

    PreferenceHeader {
        visible: !root.embeddedInCollapsible
        text: I18n.tr("Player filter")
        showReset: root.hasActiveFilter
        resetText: I18n.tr("Reset filter")
        onResetRequested: root.resetFilters()
    }

    PreferenceGroup {
        PreferenceToggle {
            text: I18n.tr("Block browsers")
            subtext: I18n.tr("Hide Chromium, Firefox, Edge, Brave, Zen, and other browser players from the bar and island")
            checked: PersonalizationConfig.barMediaBlockBrowsers
            modified: PersonalizationConfig.barMediaBlockBrowsers
            onToggled: checked => PersonalizationConfig.setBarMediaBlockBrowsers(checked)
            onResetRequested: PersonalizationConfig.setBarMediaBlockBrowsers(false)
        }

        PreferenceInput {
            id: addRuleInput
            label: I18n.tr("Add blocked player")
            subtext: I18n.tr("Match player name, desktop ID, or MPRIS bus name (case-insensitive)")
            placeholderText: I18n.tr("e.g. firefox, mpv, vlc")
            value: ""
            emptyIsValid: true
            onEditingFinished: value => {
                const trimmed = String(value || "").trim();
                if (trimmed.length > 0) {
                    root.addRule(trimmed);
                    addRuleInput.clear();
                }
            }
        }

        Repeater {
            model: PersonalizationConfig.barMediaBlockedPlayers

            delegate: PreferenceAction {
                required property string modelData

                icon: "block"
                text: modelData
                subtext: I18n.tr("Click to remove")
                trailingIcon: "close"
                onClicked: root.removeRule(modelData)
            }
        }
    }

    PreferenceHeader {
        visible: MediaService.list.length > 0
        text: I18n.tr("Running players")
    }

    PreferenceGroup {
        visible: MediaService.list.length > 0

        Repeater {
            model: MediaService.list

            delegate: PreferenceToggle {
                required property var modelData

                readonly property string playerLabel: MediaService.getIdentity(modelData)
                readonly property string ruleKey: MediaPlayerFilter.playerRuleKey(modelData)
                readonly property bool blockedByBrowser: PersonalizationConfig.barMediaBlockBrowsers && MediaPlayerFilter.isBrowserPlayer(modelData)
                readonly property bool blockedByCustom: MediaPlayerFilter.matchesBlockedList(modelData, PersonalizationConfig.barMediaBlockedPlayers)
                readonly property bool blockedForBar: blockedByBrowser || blockedByCustom
                readonly property string trackSummary: modelData && modelData.trackTitle ? (" · " + String(modelData.trackTitle)) : ""

                text: playerLabel + trackSummary
                subtext: {
                    if (blockedByBrowser && !blockedByCustom)
                        return I18n.tr("Blocked by browser filter");
                    if (blockedForBar)
                        return ruleKey ? (I18n.tr("Hidden from bar and island") + " (" + ruleKey + ")") : I18n.tr("Hidden from bar and island");
                    if (ruleKey)
                        return ruleKey;
                    return (modelData && modelData.isPlaying) ? I18n.tr("Playing") : I18n.tr("Paused");
                }
                checked: blockedForBar
                enabled: !(blockedByBrowser && !blockedByCustom)
                onToggled: checked => {
                    if (checked) {
                        if (ruleKey)
                            root.addRule(ruleKey);
                    } else {
                        root.removeMatchingRules(modelData);
                    }
                }
            }
        }
    }
}
