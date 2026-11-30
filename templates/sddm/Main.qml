// BxRig login screen for SDDM. Colours, wallpaper and the lockout rule come from theme.conf, which `bxrig login sync` rewrites
// whenever the BxRig theme changes. Plain QtQuick only (no SddmComponents), so it runs on Qt 5 and Qt 6 builds of SDDM.
import QtQuick 2.15

Rectangle {
    id: root
    width: 1280
    height: 800

    // ---- theme.conf (SDDM 0.20+ typed accessors) ----
    function str(key, fallback) { return config.keys().indexOf(key) >= 0 ? config.stringValue(key) : fallback }
    readonly property color bg1: str("bg1", "#12141c")
    readonly property color bg2: str("bg2", "#1f2440")
    readonly property color fg: str("fg", "#e8eaf6")
    readonly property color accent: str("accent", "#7aa2f7")
    readonly property color err: str("error", "#f7768e")
    readonly property bool lightTheme: str("light", "false") === "true"
    readonly property int lockTries: parseInt(str("lockTries", "3"))
    readonly property int lockMinutes: parseInt(str("lockMinutes", "10"))
    readonly property string wallpaper: str("background", "")
    function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

    // ---- state ----
    property int failures: 0
    property bool locked: failures >= lockTries
    property bool busy: false
    property bool unlocking: false
    property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0
    property string userName: userModel.lastUser
    property var sessionNames: []

    gradient: Gradient {
        GradientStop { position: 0.0; color: root.bg2 }
        GradientStop { position: 1.0; color: root.bg1 }
    }

    Image {
        anchors.fill: parent
        source: root.wallpaper.length ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        visible: status === Image.Ready
        opacity: 0.55
    }
    Rectangle {  // a scrim, so the text stays readable on a busy wallpaper
        anchors.fill: parent
        visible: root.wallpaper.length > 0
        color: root.tint(root.bg1, 0.4)
    }
    Rectangle {  // soft accent glow, bottom right
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: root.tint(root.accent, 0.16) }
        }
    }

    // ---- header: logo left, clock centre, status right (same width left and right) ----
    Item {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right; margins: root.width * 0.03 }
        height: root.height * 0.16

        Image {
            id: logo
            anchors { left: parent.left; top: parent.top }
            width: root.width * 0.21
            fillMode: Image.PreserveAspectFit
            smooth: true
            source: root.lightTheme ? "logo-for-light.png" : "logo-for-dark.png"
        }

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top }
            spacing: 2
            Text {
                id: timeText
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.fg
                font { pixelSize: root.height * 0.07; weight: Font.Light }
            }
            Text {
                id: dateText
                anchors.horizontalCenter: parent.horizontalCenter
                color: root.tint(root.fg, 0.7)
                font.pixelSize: root.height * 0.027
            }
        }

        Row {
            id: statusRow
            anchors { right: parent.right; top: parent.top }
            spacing: 8
            Rectangle {  // keyboard layout: icon and code
                visible: keyboard.layouts.length > 0
                height: root.height * 0.05; width: kbRow.width + 22; radius: height / 2
                color: root.tint(root.fg, 0.1)
                Row {
                    id: kbRow
                    anchors.centerIn: parent
                    spacing: 6
                    Canvas {  // a small keyboard drawn with strokes
                        width: 18; height: 13
                        anchors.verticalCenter: parent.verticalCenter
                        onPaint: {
                            var c = getContext("2d"); c.clearRect(0, 0, width, height)
                            c.strokeStyle = root.fg; c.fillStyle = root.fg; c.lineWidth = 1.4
                            c.strokeRect(1, 1, 16, 11)
                            for (var i = 0; i < 4; i++) c.fillRect(3.5 + i * 3.2, 4, 1.6, 1.6)
                            c.fillRect(5, 8, 8, 1.6)
                        }
                    }
                    Text {
                        text: keyboard.layouts.length ? keyboard.layouts[keyboard.currentLayout].shortName.toUpperCase() : ""
                        color: root.fg; font.pixelSize: root.height * 0.024
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                }
            }
        }
    }

    Timer {
        interval: 1000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: {
            var d = new Date()
            timeText.text = Qt.formatTime(d, "hh:mm")
            dateText.text = Qt.formatDate(d, "dddd, d MMMM")
        }
    }

    // ---- centre: avatar, name, password ----
    Column {
        id: card
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: root.height * 0.06 }
        width: Math.min(root.width * 0.34, 460)
        spacing: root.height * 0.022

        Rectangle {  // avatar: the user's picture, or the first letter
            id: avatar
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.height * 0.15; height: width; radius: width / 2
            color: root.accent
            border { width: 3; color: root.tint(root.fg, 0.35) }
            property bool hasFace: false
            Text {
                anchors.centerIn: parent
                text: root.userName.length ? root.userName.charAt(0).toUpperCase() : "?"
                color: root.bg1; font { pixelSize: parent.width * 0.46; weight: Font.DemiBold }
                visible: !avatar.hasFace
            }
            property string faceSource: ""
            Repeater {  // the picture of the user being logged in (userModel's icon role); the letter shows when there is none
                model: userModel
                delegate: Item {
                    Component.onCompleted: if (model.name === root.userName && model.icon) avatar.faceSource = String(model.icon)
                }
            }
            Canvas {  // the picture, cut to a circle (a plain clip would keep square corners)
                id: faceCanvas
                anchors.fill: parent
                readonly property string url: avatar.faceSource.length === 0 ? "" : (avatar.faceSource.charAt(0) === "/" ? "file://" + avatar.faceSource : avatar.faceSource)
                onUrlChanged: if (url.length) loadImage(url)
                onImageLoaded: { avatar.hasFace = isImageLoaded(url) && !isImageError(url); requestPaint() }
                onPaint: {
                    var c = getContext("2d"); c.clearRect(0, 0, width, height)
                    if (!avatar.hasFace) return
                    c.save(); c.beginPath(); c.arc(width / 2, height / 2, width / 2, 0, 2 * Math.PI); c.clip()
                    c.drawImage(url, 0, 0, width, height); c.restore()
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.userName
            color: root.fg; font { pixelSize: root.height * 0.04; weight: Font.DemiBold }
        }

        Rectangle {  // password field
            id: field
            width: parent.width; height: root.height * 0.07; radius: height / 2
            color: root.tint(root.fg, 0.1)
            border { width: 1.5; color: root.locked || root.failures > 0 ? root.err : root.tint(root.fg, 0.25) }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            TextInput {
                id: password
                anchors { left: parent.left; right: goBtn.left; verticalCenter: parent.verticalCenter; leftMargin: 22; rightMargin: 8 }
                echoMode: TextInput.Password
                passwordCharacter: "•"
                color: root.fg
                font.pixelSize: root.height * 0.032
                clip: true
                focus: true
                enabled: !root.busy && !root.locked
                selectByMouse: true
                Keys.onReturnPressed: root.submit()
                Keys.onEnterPressed: root.submit()
            }
            Text {
                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 22 }
                visible: password.text.length === 0
                text: "Password"
                color: root.tint(root.fg, 0.5); font.pixelSize: root.height * 0.032
            }
            Rectangle {
                id: goBtn
                width: parent.height * 0.62; height: width; radius: width / 2
                anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 8 }
                color: root.accent
                Text { anchors.centerIn: parent; text: "→"; color: root.bg1; font { pixelSize: parent.width * 0.55; weight: Font.Bold } }
                MouseArea { anchors.fill: parent; onClicked: root.submit() }
            }

            // Mac-style shake on a wrong password
            transform: Translate { id: shakeOffset; x: 0 }
            SequentialAnimation {
                id: shake
                NumberAnimation { target: shakeOffset; property: "x"; to: -14; duration: 55 }
                NumberAnimation { target: shakeOffset; property: "x"; to: 14; duration: 70 }
                NumberAnimation { target: shakeOffset; property: "x"; to: -10; duration: 60 }
                NumberAnimation { target: shakeOffset; property: "x"; to: 8; duration: 55 }
                NumberAnimation { target: shakeOffset; property: "x"; to: -4; duration: 45 }
                NumberAnimation { target: shakeOffset; property: "x"; to: 0; duration: 40 }
            }
        }

        Text {  // the message under the field
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: root.locked
                ? "Too many wrong tries. The account is locked for " + root.lockMinutes + " minutes."
                : (root.failures > 0 ? "Wrong password. " + (root.lockTries - root.failures) + (root.lockTries - root.failures === 1 ? " try" : " tries") + " left." : " ")
            color: root.failures > 0 ? root.err : root.fg
            font.pixelSize: root.height * 0.024
        }
    }

    // ---- bottom: session selector left, power right ----
    Item {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.width * 0.03 }
        height: root.height * 0.07

        Item {
            id: sessionBox
            anchors { left: parent.left; bottom: parent.bottom }
            width: sessionPill.width; height: sessionPill.height
            property bool open: false
            Rectangle {
                id: sessionPill
                height: root.height * 0.055; width: sessionLabel.width + 56; radius: height / 2
                color: "transparent"
                border { width: 1; color: root.tint(root.fg, 0.3) }
                Row {
                    id: sessionLabel
                    anchors.centerIn: parent
                    spacing: 8
                    Rectangle { width: 16; height: 11; radius: 2; color: "transparent"; border { width: 1.4; color: root.fg }
                        anchors.verticalCenter: parent.verticalCenter }
                    Text { text: (root.sessionNames[root.sessionIndex] || "") + " ▾"; color: root.fg; font.pixelSize: root.height * 0.024
                        anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea { anchors.fill: parent; onClicked: sessionBox.open = !sessionBox.open }
            }
            Rectangle {  // the list opens upward
                visible: sessionBox.open
                anchors { left: parent.left; bottom: sessionPill.top; bottomMargin: 8 }
                width: Math.max(220, sessionPill.width); height: sessionList.height + 16; radius: 14
                color: Qt.rgba(root.bg1.r, root.bg1.g, root.bg1.b, 0.95)
                border { width: 1; color: root.tint(root.fg, 0.3) }
                Column {
                    id: sessionList
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    Repeater {
                        id: sessionRepeater
                        model: sessionModel
                        delegate: Rectangle {
                            Component.onCompleted: { var n = root.sessionNames.slice(); n[index] = model.name; root.sessionNames = n }
                            width: sessionList.width; height: root.height * 0.05; radius: 8
                            color: index === root.sessionIndex ? root.tint(root.accent, 0.3) : "transparent"
                            Text { anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                                text: model.name; color: root.fg; font.pixelSize: root.height * 0.024 }
                            Text { anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 12 }
                                visible: index === root.sessionIndex; text: "✓"; color: root.accent; font.pixelSize: root.height * 0.024 }
                            MouseArea { anchors.fill: parent; onClicked: { root.sessionIndex = index; sessionBox.open = false } }
                        }
                    }
                }
            }
        }

        Rectangle {  // Power: a small menu
            id: powerPill
            anchors { right: parent.right; bottom: parent.bottom }
            height: root.height * 0.055; width: powerLabel.width + 40; radius: height / 2
            color: "transparent"
            border { width: 1; color: root.tint(root.fg, 0.3) }
            property bool open: false
            Row {
                id: powerLabel
                anchors.centerIn: parent
                spacing: 8
                Text { text: "⏻"; color: root.fg; font.pixelSize: root.height * 0.026; anchors.verticalCenter: parent.verticalCenter }
                Text { text: "Power"; color: root.fg; font.pixelSize: root.height * 0.024; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea { anchors.fill: parent; onClicked: powerPill.open = !powerPill.open }
            Rectangle {
                visible: powerPill.open
                anchors { right: parent.right; bottom: parent.top; bottomMargin: 8 }
                width: 200; height: powerList.height + 16; radius: 14
                color: Qt.rgba(root.bg1.r, root.bg1.g, root.bg1.b, 0.95)
                border { width: 1; color: root.tint(root.fg, 0.3) }
                Column {
                    id: powerList
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    Repeater {
                        model: [
                            { label: "Suspend", ok: sddm.canSuspend, act: 0 },
                            { label: "Restart", ok: sddm.canReboot, act: 1 },
                            { label: "Shut down", ok: sddm.canPowerOff, act: 2 }
                        ]
                        delegate: Rectangle {
                            visible: modelData.ok
                            width: powerList.width; height: modelData.ok ? root.height * 0.05 : 0; radius: 8
                            color: "transparent"
                            Text { anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                                text: modelData.label; color: root.fg; font.pixelSize: root.height * 0.024 }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: { if (modelData.act === 0) sddm.suspend(); else if (modelData.act === 1) sddm.reboot(); else sddm.powerOff() }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- login ----
    function submit() {
        if (busy || locked || password.text.length === 0) return
        busy = true
        sddm.login(userName, password.text, sessionIndex)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.busy = false
            root.failures += 1
            password.text = ""
            shake.restart()
            password.forceActiveFocus()
        }
        function onLoginSucceeded() { root.failures = 0; root.unlocking = true }
    }

    Component.onCompleted: password.forceActiveFocus()
}
