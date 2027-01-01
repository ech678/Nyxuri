import QtQuick
import QtQuick.Layouts
import qs.commons
import qs.ui
import "../common"

// Fork & Trim: clavis-15403b9/shell/Modules/Keystone/LyricsContent/VerticalLyricsLayout.qml
// Vertical rail lyrics face: concentric artwork at top, tokenized vertical CJK
// characters + edge-rotated Latin words in the middle, and mini status at tail.
Item {
    id: root

    required property Item di
    property string lyricText: ""
    property string artUrl: ""
    property bool showMediaArt: true
    property bool isPlaying: false
    property real progress: 0
    property color lyricColor: Appearance.colors.colOnLayer0
    property color accentColor: Appearance.colors.colPrimary

    readonly property string edge: di && di.barAxes ? String(di.barAxes.position || "left") : "left"
    readonly property int maxTokens: 8
    readonly property var tokens: tokenize(root.lyricText, root.maxTokens)

    function isCjk(character): bool {
        return /[\u3040-\u30ff\u3400-\u4dbf\u4e00-\u9fff\uac00-\ud7af]/.test(character);
    }

    function isLatinCore(character): bool {
        return /[A-Za-z0-9]/.test(character);
    }

    function isLatinPunctuation(character): bool {
        return /['’\-….,!?]/.test(character);
    }

    function tokenize(text, limit): var {
        const result = [];
        const source = String(text || "").trim();
        let index = 0;
        while (index < source.length && result.length < limit) {
            const character = source[index];
            if (/\s/.test(character)) {
                index += 1;
                continue;
            }
            if (isCjk(character)) {
                result.push({
                    text: character,
                    latin: false
                });
                index += 1;
                continue;
            }
            if (isLatinCore(character)) {
                let token = character;
                index += 1;
                while (index < source.length && (isLatinCore(source[index]) || isLatinPunctuation(source[index]))) {
                    token += source[index];
                    index += 1;
                }
                result.push({
                    text: token,
                    latin: true
                });
                continue;
            }
            result.push({
                text: character,
                latin: false
            });
            index += 1;
        }
        return result;
    }

    readonly property real artSize: Math.max(20, Math.round((di ? di.railCrossSize : 36) - 10))
    readonly property int computedLength: Math.max(88, Math.round(contentColumn.implicitHeight + 16))

    onComputedLengthChanged: {
        if (di && di.lyricsRailContentLength !== undefined)
            di.lyricsRailContentLength = root.computedLength;
    }
    Component.onCompleted: {
        if (di && di.lyricsRailContentLength !== undefined)
            di.lyricsRailContentLength = root.computedLength;
    }

    ColumnLayout {
        id: contentColumn
        anchors.centerIn: parent
        width: parent.width
        spacing: 6

        DiLyricsArt {
            Layout.alignment: Qt.AlignHCenter
            visible: root.showMediaArt
            mediaVisible: root.showMediaArt
            width: root.artSize
            height: root.artSize
            artUrl: root.artUrl
            isPlaying: root.isPlaying
            onClicked: {
                if (root.di && root.di.activePlayer && typeof root.di.activePlayer.togglePlaying === "function")
                    root.di.activePlayer.togglePlaying();
            }
        }

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            visible: !root.showMediaArt
            text: "lyrics"
            iconSize: Math.round(M3Tokens.size.iconS * BarScale.iconFor(root.di ? root.di.widgetBar : null))
            fill: 1
            color: root.lyricColor
        }

        Column {
            id: tokenStack
            Layout.alignment: Qt.AlignHCenter
            width: parent.width
            spacing: 2

            Repeater {
                model: root.tokens
                delegate: Item {
                    required property var modelData
                    readonly property bool latin: modelData.latin

                    width: tokenStack.width
                    height: latin ? Math.ceil(tokenGlyph.implicitWidth) : Math.max(M3Tokens.type.baseline.bodySmall.size + 4, Math.ceil(tokenGlyph.implicitHeight))

                    StyledText {
                        id: tokenGlyph
                        anchors.centerIn: parent
                        text: parent.modelData.text
                        useNumericFont: false
                        color: root.lyricColor
                        font.family: BarScale.fontFamilyFor(root.di ? root.di.widgetBar : null, root.di ? root.di.widgetEntry : null)
                        font.pixelSize: Math.round(M3Tokens.type.baseline.bodySmall.size * BarScale.fontFor(root.di ? root.di.widgetBar : null))
                        font.weight: Font.DemiBold
                        rotation: parent.latin ? (root.edge === "left" ? -90 : 90) : 0
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }
}
