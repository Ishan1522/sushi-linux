import QtQuick
import QtQuick.Controls.Basic

// Login screen. SDDM provides sddm, config, userModel, sessionModel and keyboard.
Rectangle {
    id: root
    width: 1920
    height: 1080
    color: "#08161B"

    // Sizes are written for a 1080-pixel-high screen and scaled from there.
    readonly property real u: height / 1080
    readonly property color pink: "#FF4F9A"
    readonly property color cyan: "#35E0E8"
    readonly property color steam: "#F2FBFA"
    property bool busy: false
    property string notice: ""

    function login() {
        if (busy) return
        notice = ""
        busy = true
        sddm.login(user.text, password.text, session.currentIndex)
    }

    Component.onCompleted: (user.text === "" ? user : password).forceActiveFocus()

    FontLoader { id: display; source: "fonts/DelaGothicOne-Latin.ttf" }
    FontLoader { id: body; source: "fonts/ZenMaruGothic-Bold-Latin.ttf" }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            root.notice = "That didn't work. Try again."
            password.clear()
            password.forceActiveFocus()
        }
    }

    // Anchored left so the bare wall behind the panel stays in view on any aspect ratio.
    Image {
        anchors.fill: parent
        source: config.background
        fillMode: Image.PreserveAspectCrop
        horizontalAlignment: Image.AlignLeft
        verticalAlignment: Image.AlignTop
    }

    component Field: TextField {
        width: parent.width
        height: 50 * root.u
        leftPadding: 16 * root.u
        rightPadding: 16 * root.u
        verticalAlignment: TextInput.AlignVCenter
        color: root.steam
        placeholderTextColor: "#A9C6CA"
        selectionColor: root.pink
        selectedTextColor: "#1A0410"
        font { family: body.name; pixelSize: 19 * root.u }
        background: Rectangle {
            color: "#10252C"
            radius: 4 * root.u
            border.width: (parent.activeFocus ? 3 : 1) * root.u
            border.color: parent.activeFocus ? root.cyan : "#5C8790"
        }
    }

    component PowerButton: Button {
        id: pb
        height: 44 * root.u
        leftPadding: 12 * root.u
        rightPadding: 12 * root.u
        contentItem: Text {
            text: pb.text
            color: pb.hovered || pb.activeFocus ? "#1A0410" : root.steam
            font { family: body.name; pixelSize: 17 * root.u }
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: 4 * root.u
            color: pb.hovered || pb.activeFocus ? root.cyan : "#0A0F14"
        }
        Keys.onReturnPressed: clicked()
    }

    // Wall brackets, then the sign itself.
    Repeater {
        model: 2
        Rectangle {
            x: sign.x + (index ? sign.width - 74 * root.u : 60 * root.u)
            y: 0
            width: 14 * root.u
            height: sign.y + 8 * root.u
            color: "#071014"
        }
    }

    Repeater {
        model: 5
        Rectangle {
            readonly property real g: (5 - index) * 5 * root.u
            x: sign.x - g; y: sign.y - g
            width: sign.width + 2 * g; height: sign.height + 2 * g
            radius: sign.radius + g
            color: root.pink
            opacity: 0.05
        }
    }

    Rectangle {
        id: sign
        x: 52 * root.u
        y: 34 * root.u
        width: 424 * root.u
        height: 462 * root.u
        radius: 14 * root.u
        color: "#0A0F14"
        border { width: 5 * root.u; color: root.pink }

        Column {
            anchors { fill: parent; leftMargin: 28 * root.u; rightMargin: 28 * root.u; topMargin: 16 * root.u }
            spacing: 12 * root.u

            Column {
                width: parent.width
                Text {
                    id: clock
                    color: "#FFC4DC"
                    font { family: display.name; pixelSize: 68 * root.u }
                }
                Text {
                    id: date
                    color: root.steam
                    font { family: body.name; pixelSize: 20 * root.u }
                }
                Timer {
                    interval: 1000; running: true; repeat: true; triggeredOnStart: true
                    onTriggered: {
                        const now = new Date()
                        clock.text = Qt.formatTime(now, Qt.locale().timeFormat(Locale.ShortFormat))
                        date.text = now.toLocaleDateString(Qt.locale(), "dddd, MMMM d")
                    }
                }
            }

            Field {
                id: user
                placeholderText: "Username"
                text: userModel.lastUser
                KeyNavigation.tab: password
                onAccepted: password.forceActiveFocus()
            }

            Field {
                id: password
                placeholderText: "Password"
                echoMode: TextInput.Password
                KeyNavigation.tab: enter
                onAccepted: root.login()
            }

            Button {
                id: enter
                width: parent.width
                height: 50 * root.u
                enabled: !root.busy
                KeyNavigation.tab: session
                onClicked: root.login()
                Keys.onReturnPressed: root.login()
                contentItem: Text {
                    text: root.busy ? "Coming in" : "Log in"
                    color: "#1A0410"
                    font { family: body.name; pixelSize: 20 * root.u }
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
                background: Rectangle {
                    radius: 4 * root.u
                    color: enter.hovered || enter.activeFocus ? "#FF86B9" : root.pink
                    border { width: enter.activeFocus ? 3 * root.u : 0; color: root.steam }
                }
            }

            Text {
                width: parent.width
                height: 24 * root.u
                color: "#FFC145"
                font { family: body.name; pixelSize: 17 * root.u }
                text: root.notice !== "" ? root.notice : (keyboard.capsLock ? "Caps Lock is on" : "")
            }

            ComboBox {
                id: session
                width: parent.width
                height: 44 * root.u
                model: sessionModel
                textRole: "name"
                currentIndex: sessionModel.lastIndex
                font { family: body.name; pixelSize: 17 * root.u }
                contentItem: Text {
                    leftPadding: 16 * root.u
                    text: session.displayText
                    color: root.steam
                    font: session.font
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                background: Rectangle {
                    color: "#10252C"
                    radius: 4 * root.u
                    border.width: (session.activeFocus ? 3 : 1) * root.u
                    border.color: session.activeFocus ? root.cyan : "#5C8790"
                }
                indicator: Text {
                    x: session.width - width - 16 * root.u
                    anchors.verticalCenter: parent.verticalCenter
                    text: "\u25BE"
                    color: root.cyan
                    font.pixelSize: 20 * root.u
                }
                delegate: ItemDelegate {
                    id: option
                    required property int index
                    required property string name
                    width: session.width
                    height: 44 * root.u
                    highlighted: session.highlightedIndex === index
                    contentItem: Text {
                        text: option.name
                        color: option.highlighted ? "#1A0410" : root.steam
                        font: session.font
                        verticalAlignment: Text.AlignVCenter
                    }
                    background: Rectangle { color: option.highlighted ? root.cyan : "#10252C" }
                }
            }
        }
    }

    Row {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 40 * root.u; bottomMargin: 28 * root.u }
        spacing: 8 * root.u
        PowerButton { text: "Sleep"; visible: sddm.canSuspend; onClicked: sddm.suspend() }
        PowerButton { text: "Restart"; visible: sddm.canReboot; onClicked: sddm.reboot() }
        PowerButton { text: "Shut down"; visible: sddm.canPowerOff; onClicked: sddm.powerOff() }
    }
}
