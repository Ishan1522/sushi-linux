// Sushi Linux SDDM theme. Plain QtQuick (no extra QML modules) so it works on
// both the desktop and lite roles. background.png is copied in at install time.
import QtQuick 2.15

Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#0b1611"

    readonly property color accent: config.accent ? config.accent : "#ff8c69"
    readonly property color rice: "#e6ebe6"
    readonly property color muted: "#8fbf9f"
    readonly property string fontName: "JetBrainsMono Nerd Font"
    readonly property real unit: Math.max(0.6, Math.min(width / 1920, height / 1080))

    property date now: new Date()
    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: root.now = new Date()
    }

    Image {
        anchors.fill: parent
        source: "background.png"
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    // Left column: clock, date, login
    Column {
        id: column
        x: root.width * 0.10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 0

        Text {
            text: Qt.formatTime(root.now, "hh:mm")
            color: root.rice
            font.family: root.fontName
            font.pixelSize: 120 * root.unit
            font.weight: Font.Light
        }
        Text {
            text: Qt.formatDate(root.now, "dddd, d MMMM")
            color: root.accent
            font.family: root.fontName
            font.pixelSize: 22 * root.unit
            bottomPadding: 56 * root.unit
        }

        // user (click to switch when there is more than one)
        ListView {
            id: userList
            width: 420 * root.unit
            height: 34 * root.unit
            model: userModel
            currentIndex: userModel.lastIndex
            clip: true
            interactive: false
            keyNavigationWraps: true
            highlightRangeMode: ListView.StrictlyEnforceRange
            preferredHighlightBegin: 0
            preferredHighlightEnd: height
            highlightMoveDuration: 0
            delegate: Item {
                width: userList.width
                height: userList.height
                property string userName: model.name
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: (userList.count > 1 ? "\u2039  " : "") + (model.realName ? model.realName : model.name)
                          + (userList.count > 1 ? "  \u203a" : "")
                    color: root.muted
                    font.family: root.fontName
                    font.pixelSize: 18 * root.unit
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: userList.count > 1
                    onClicked: userList.incrementCurrentIndex()
                }
            }
        }

        Item { width: 1; height: 8 * root.unit }

        // password field
        Rectangle {
            id: field
            width: 420 * root.unit
            height: 54 * root.unit
            radius: 14 * root.unit
            color: Qt.rgba(11 / 255, 22 / 255, 17 / 255, 0.78)
            border.width: 2
            border.color: password.activeFocus ? root.accent : Qt.rgba(1, 1, 1, 0.10)

            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 20 * root.unit
                visible: password.text.length === 0
                text: "Password"
                color: "#4f6a5b"
                font.family: root.fontName
                font.pixelSize: 18 * root.unit
            }

            TextInput {
                id: password
                anchors.fill: parent
                anchors.leftMargin: 20 * root.unit
                anchors.rightMargin: 56 * root.unit
                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                passwordCharacter: "\u2022"
                color: root.rice
                selectionColor: root.accent
                selectedTextColor: "#0b1611"
                font.family: root.fontName
                font.pixelSize: 20 * root.unit
                focus: true
                clip: true
                onAccepted: root.tryLogin()
                Keys.onEscapePressed: text = ""
            }

            // arrow button
            Rectangle {
                width: 38 * root.unit
                height: 38 * root.unit
                radius: 10 * root.unit
                anchors.right: parent.right
                anchors.rightMargin: 8 * root.unit
                anchors.verticalCenter: parent.verticalCenter
                color: root.accent
                opacity: arrowArea.pressed ? 0.7 : 1.0
                Text {
                    anchors.centerIn: parent
                    text: "\u2192"
                    color: "#0b1611"
                    font.pixelSize: 22 * root.unit
                    font.bold: true
                }
                MouseArea { id: arrowArea; anchors.fill: parent; onClicked: root.tryLogin() }
            }
        }

        Text {
            id: message
            topPadding: 14 * root.unit
            text: ""
            color: "#ff6b6b"
            font.family: root.fontName
            font.pixelSize: 15 * root.unit
        }
    }

    function tryLogin() {
        if (password.text.length === 0) return
        message.text = ""
        sddm.login(userList.currentItem ? userList.currentItem.userName : userModel.lastUser,
                   password.text, sessionList.currentIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            message.text = "Wrong password, try again"
            password.text = ""
            password.forceActiveFocus()
        }
    }

    // Bottom bar: session on the left, power on the right
    ListView {
        id: sessionList
        x: 40 * root.unit
        y: root.height - height - 36 * root.unit
        width: 360 * root.unit
        height: 30 * root.unit
        model: sessionModel
        currentIndex: sessionModel.lastIndex
        clip: true
        interactive: false
        keyNavigationWraps: true
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: 0
        preferredHighlightEnd: height
        highlightMoveDuration: 0
        delegate: Item {
            width: sessionList.width
            height: sessionList.height
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: model.name + (sessionList.count > 1 ? "  \u25be" : "")
                color: root.muted
                font.family: root.fontName
                font.pixelSize: 15 * root.unit
            }
            MouseArea {
                anchors.fill: parent
                enabled: sessionList.count > 1
                onClicked: sessionList.incrementCurrentIndex()
            }
        }
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 40 * root.unit
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36 * root.unit
        spacing: 12 * root.unit

        Repeater {
            model: [
                { label: "Reboot",    ok: sddm.canReboot,   act: 0 },
                { label: "Shut down", ok: sddm.canPowerOff, act: 1 }
            ]
            delegate: Rectangle {
                visible: modelData.ok
                width: btnText.width + 32 * root.unit
                height: 34 * root.unit
                radius: 10 * root.unit
                color: btnArea.containsMouse ? Qt.rgba(1, 140 / 255, 105 / 255, 0.2) : Qt.rgba(11 / 255, 22 / 255, 17 / 255, 0.78)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)
                Text {
                    id: btnText
                    anchors.centerIn: parent
                    text: modelData.label
                    color: btnArea.containsMouse ? root.accent : root.rice
                    font.family: root.fontName
                    font.pixelSize: 14 * root.unit
                }
                MouseArea {
                    id: btnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: modelData.act === 0 ? sddm.reboot() : sddm.powerOff()
                }
            }
        }
    }

    Component.onCompleted: password.forceActiveFocus()
}
