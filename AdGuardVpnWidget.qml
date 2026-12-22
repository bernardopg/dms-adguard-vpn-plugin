import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    pluginId: "adguardVPplugin"
    layerNamespacePlugin: "adguard-vpn"

    // Sizes come from Theme tokens, so the popout follows the shell's density
    // and shape settings. The few layout constants without a token are named
    // here once, in terms of tokens.
    readonly property real controlHeight: Theme.buttonHeightS
    readonly property real chipHeight: Theme.buttonHeightXXS
    readonly property real sideButtonWidth: Theme.iconButtonSize * 3 + Theme.spacingM
    readonly property real pillTextMaxWidth: Theme.iconButtonSize * 3.5

    // This instance's entry in AdGuardVpnService.liveSurfaces.
    readonly property string surfaceKey: `widget-${Date.now()}-${Math.random()}`

    // `surfaceLive` is the host's word on whether drawing this pill / tile is
    // useful: false for a hidden surface, a powered-off monitor or a failed
    // visibility condition.
    onSurfaceLiveChanged: AdGuardVpnService.setSurfaceLive(root.surfaceKey, root.surfaceLive)
    Component.onDestruction: AdGuardVpnService.setSurfaceLive(root.surfaceKey, false)

    property string locationsSearchText: ""
    property int locationsDisplayLimit: 8
    property string dnsInputText: ""

    onLocationsSearchTextChanged: locationsDisplayLimit = 8
    property bool dnsInputFocused: false
    property bool showLocationInBar: pluginData.showLocationInBar !== undefined ? pluginData.showLocationInBar : true
    // Reactive: re-evaluates whenever pluginData is (re)populated, so it never
    // races widget initialization the way an imperative onCompleted copy did.
    readonly property string savedDefaultLocation: pluginData.defaultLocation || ""

    readonly property bool commandsAvailable: AdGuardVpnService.cliAvailable && !AdGuardVpnService.commandRunning
    readonly property string loginCommand: AdGuardVpnService.adguardBinary || "adguardvpn-cli"
    readonly property color heroAccent: !AdGuardVpnService.cliAvailable ? Theme.warning : (AdGuardVpnService.isConnected ? Theme.primary : Theme.surfaceText)

    readonly property var filteredLocations: {
        const source = AdGuardVpnService.locations || [];
        const favorites = [];
        const others = [];

        for (let i = 0; i < source.length; i++) {
            const item = source[i] || {};
            if (AdGuardVpnService.isFavoriteLocation(item)) {
                favorites.push(item);
            } else {
                others.push(item);
            }
        }

        const sortedSource = favorites.concat(others);
        const query = (root.locationsSearchText || "").toString().trim().toLowerCase();
        if (!query) {
            return sortedSource;
        }

        const filtered = [];
        for (let i = 0; i < sortedSource.length; i++) {
            const item = sortedSource[i] || {};
            const iso = (item.iso || "").toString().toLowerCase();
            const city = (item.city || "").toString().toLowerCase();
            const country = (item.country || "").toString().toLowerCase();
            const label = `${city}, ${country} (${iso})`;

            if (iso.indexOf(query) >= 0 || city.indexOf(query) >= 0 || country.indexOf(query) >= 0 || label.indexOf(query) >= 0) {
                filtered.push(item);
            }
        }
        return filtered;
    }

    function t(key, fallback, params) {
        return AdGuardVpnI18n.tr(key, fallback, params);
    }

    readonly property string barIconName: {
        if (!AdGuardVpnService.cliAvailable) {
            return "warning";
        }
        if (AdGuardVpnService.commandRunning) {
            return "sync";
        }
        return AdGuardVpnService.isConnected ? "shield_lock" : "shield";
    }

    readonly property color barIconColor: {
        if (!AdGuardVpnService.cliAvailable) {
            return Theme.warning;
        }
        if (AdGuardVpnService.isConnected) {
            return Theme.primary;
        }
        return Theme.widgetIconColor;
    }

    readonly property string barText: {
        if (!AdGuardVpnService.cliAvailable) {
            return root.t("bar.cli", "CLI");
        }
        if (AdGuardVpnService.commandRunning) {
            return root.t("bar.pending", "...");
        }
        if (AdGuardVpnService.isConnected) {
            return root.formatLocationName(AdGuardVpnService.connectedLocation) || root.t("bar.connected_short", "Connected");
        }
        return root.t("bar.off", "Off");
    }

    readonly property string heroTitle: {
        if (!AdGuardVpnService.cliAvailable) {
            return root.t("status.cli_unavailable", "adguardvpn-cli unavailable");
        }
        if (AdGuardVpnService.isConnected) {
            return root.t("summary.connected_to", "Connected to {location}", {
                location: root.formatLocationName(root.safeText(AdGuardVpnService.connectedLocation, root.t("summary.location_unknown", "location unknown")))
            });
        }
        return root.safeText(AdGuardVpnService.statusSummary, root.t("status.disconnected", "Disconnected"));
    }

    // The last failed action stays visible until the next action starts; a
    // plain status error (lastError) only lasts until the next good poll.
    readonly property string heroError: AdGuardVpnService.lastError || (AdGuardVpnService.commandRunning ? "" : AdGuardVpnService.actionError)

    readonly property string heroSupportingText: {
        if (root.heroError) {
            return root.heroError;
        }
        if (!AdGuardVpnService.cliAvailable) {
            return root.t("hero.unavailable_hint", "Check the CLI path and session state in settings.");
        }
        if (AdGuardVpnService.commandRunning) {
            return root.t("status.running_command", "Running: {command}", {
                command: root.commandLabel(AdGuardVpnService.runningCommand)
            });
        }
        if (AdGuardVpnService.isConnected) {
            return root.t("hero.connected_hint", "Traffic is protected. Switch regions or tune the transport at any time.");
        }
        return root.t("hero.offline_hint", "Ready to secure traffic, switch regions, and tune transport behavior.");
    }

    // Header line of the popout: same state as the Service summary, with the
    // location formatted like everywhere else in the UI.
    readonly property string statusLine: {
        if (!AdGuardVpnService.cliAvailable) {
            return root.t("popout.details.cli_unavailable", "adguardvpn-cli not available");
        }
        if (AdGuardVpnService.isConnected && AdGuardVpnService.connectedLocation) {
            return root.t("status.connected", "Connected ({location})", {
                location: root.formatLocationName(AdGuardVpnService.connectedLocation)
            });
        }
        return AdGuardVpnService.statusSummary;
    }

    // Human label for a Service operation id such as "connectFastest.prepare".
    function commandLabel(operation) {
        const id = (operation || "").toString().split(".")[0];
        if (id === "connectFastest") {
            return root.t("action.fastest", "Fastest");
        }
        if (id === "connectLocation") {
            return root.t("action.connect", "Connect");
        }
        if (id === "disconnect") {
            return root.t("action.disconnect", "Disconnect");
        }
        if (id === "setMode") {
            return root.t("config.mode", "Mode");
        }
        if (id === "setProtocol") {
            return root.t("config.protocol", "Protocol");
        }
        if (id === "setUpdateChannel") {
            return root.t("config.update_channel", "Update channel");
        }
        if (id === "setDns") {
            return root.t("config.dns_upstream", "DNS upstream");
        }
        return id;
    }

    function formatTimestamp(ms) {
        if (!ms || ms <= 0) {
            return root.t("time.never", "never");
        }

        try {
            return new Date(ms).toLocaleTimeString(Qt.locale(AdGuardVpnI18n.normalizedLocale), Locale.ShortFormat);
        } catch (error) {
            return root.t("time.unknown", "unknown");
        }
    }

    function safeText(value, fallback) {
        if (value === undefined || value === null || value === "") {
            return fallback;
        }
        return value;
    }

    function pingToneColor(ping) {
        if (ping < 0) {
            return Theme.surfaceVariantText;
        }
        if (ping < 80) {
            return Theme.success;
        }
        if (ping < 150) {
            return Theme.warning;
        }
        return Theme.error;
    }

    function formatLocationName(value) {
        const text = (value || "").toString();
        if (!text) {
            return text;
        }
        return text.toLowerCase().replace(/(^|[\s-])(\S)/g, (match, sep, ch) => sep + ch.toUpperCase());
    }

    component VpnActionButton: StyledRect {
        id: buttonRoot

        required property string iconName
        required property string label
        property string description: ""
        property bool active: false
        property bool actionEnabled: true
        property bool prominent: false
        property bool compact: false
        readonly property bool emphasized: active || prominent
        readonly property bool showLeadingIcon: iconName.length > 0 && (!compact || width >= 104)

        signal triggered

        // Always a tab stop: binding this to `actionEnabled` made Qt reject the
        // change (and log a warning) whenever a focused button disabled itself,
        // which is exactly what happens while its own command is running.
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.description: description
        Accessible.onPressAction: {
            if (actionEnabled) {
                triggered();
            }
        }
        Keys.onReturnPressed: {
            if (actionEnabled) {
                triggered();
            }
        }
        Keys.onEnterPressed: {
            if (actionEnabled) {
                triggered();
            }
        }
        Keys.onSpacePressed: {
            if (actionEnabled) {
                triggered();
            }
        }

        implicitHeight: {
            if (compact) {
                return root.controlHeight;
            }
            // Tall enough for the label plus a two-line description.
            return Math.max(Theme.buttonHeightM, actionText.implicitHeight + Theme.spacingM * 2);
        }
        radius: Theme.cornerRadius
        color: {
            if (!actionEnabled) {
                return Theme.surfaceContainer;
            }
            if (emphasized) {
                return Theme.primaryContainer;
            }
            return buttonMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer;
        }
        border.width: 1
        border.color: {
            if (buttonRoot.activeFocus) {
                return Theme.primary;
            }
            if (emphasized) {
                return Theme.withAlpha(Theme.primary, 0.42);
            }
            return buttonMouse.containsMouse ? Theme.withAlpha(Theme.surfaceText, 0.18) : Theme.outlineVariant;
        }
        opacity: actionEnabled ? 1 : 0.52
        scale: actionEnabled && buttonMouse.containsMouse ? 1.01 : 1.0
        clip: true

        Behavior on color {
            ColorAnimation {
                duration: 140
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: 140
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: 140
            }
        }

        RowLayout {
            id: actionRow
            anchors.fill: parent
            anchors.leftMargin: compact ? Theme.spacingS : Theme.spacingM
            anchors.rightMargin: compact ? Theme.spacingS : Theme.spacingM
            anchors.topMargin: compact ? Theme.spacingS : Theme.spacingM
            anchors.bottomMargin: compact ? Theme.spacingS : Theme.spacingM
            spacing: compact ? Theme.spacingXS : Theme.spacingS

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                visible: buttonRoot.showLeadingIcon
                width: compact ? Theme.iconSize : root.chipHeight
                height: width
                radius: Theme.fullRadius(width, height)
                color: buttonRoot.emphasized ? Theme.withAlpha(Theme.primary, 0.18) : Theme.withAlpha(Theme.surfaceText, 0.08)

                DIcon {
                    anchors.centerIn: parent
                    name: buttonRoot.iconName
                    size: Theme.iconSizeSmall
                    color: buttonRoot.emphasized ? Theme.primary : Theme.surfaceText
                }
            }

            Column {
                id: actionText
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                spacing: compact ? 0 : Theme.spacingXXS

                StyledText {
                    width: parent.width
                    text: buttonRoot.label
                    font.pixelSize: compact ? Theme.fontSizeSmall - 1 : Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                    color: buttonRoot.emphasized ? Theme.primary : Theme.surfaceText
                    horizontalAlignment: buttonRoot.showLeadingIcon ? Text.AlignLeft : Text.AlignHCenter
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }

                StyledText {
                    visible: !compact && buttonRoot.description.length > 0
                    width: parent.width
                    text: buttonRoot.description
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall - 1
                    wrapMode: Text.WordWrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }
            }
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            enabled: buttonRoot.actionEnabled
            hoverEnabled: true
            cursorShape: buttonRoot.actionEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: buttonRoot.triggered()
        }
    }

    component EmptyStateCard: Rectangle {
        id: emptyRoot

        required property string title
        required property string body
        property string actionLabel: ""
        property string actionIcon: "refresh"
        property bool actionEnabled: true

        signal actionTriggered

        width: parent ? parent.width : implicitWidth
        implicitHeight: emptyColumn.implicitHeight + Theme.spacingL * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.withAlpha(Theme.surfaceText, 0.08)

        Column {
            id: emptyColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingS

            Rectangle {
                width: Theme.iconButtonSize
                height: width
                radius: Theme.fullRadius(width, height)
                color: Theme.withAlpha(root.heroAccent, 0.14)
                border.width: 1
                border.color: Theme.withAlpha(root.heroAccent, 0.22)

                DIcon {
                    anchors.centerIn: parent
                    name: emptyRoot.actionIcon
                    size: Theme.iconSizeMedium
                    color: root.heroAccent
                }
            }

            StyledText {
                width: parent.width
                text: emptyRoot.title
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
            }

            StyledText {
                width: parent.width
                text: emptyRoot.body
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                wrapMode: Text.WordWrap
            }

            VpnActionButton {
                visible: emptyRoot.actionLabel.length > 0
                width: Math.min(parent.width, root.sideButtonWidth + Theme.iconButtonSize)
                iconName: emptyRoot.actionIcon
                label: emptyRoot.actionLabel
                compact: true
                actionEnabled: emptyRoot.actionEnabled
                onTriggered: emptyRoot.actionTriggered()
            }
        }
    }

    component TagChip: Rectangle {
        id: chipRoot

        required property string text
        property color toneColor: Theme.primary
        property bool strong: false

        implicitWidth: chipLabel.implicitWidth + Theme.spacingM * 2
        implicitHeight: root.chipHeight
        radius: Theme.fullRadius(width, height)
        color: strong ? Theme.withAlpha(toneColor, 0.18) : Theme.withAlpha(Theme.surfaceContainerHighest, 0.68)
        border.width: 1
        border.color: strong ? Theme.withAlpha(toneColor, 0.35) : Theme.outlineVariant

        StyledText {
            id: chipLabel
            anchors.centerIn: parent
            text: chipRoot.text
            color: chipRoot.strong ? chipRoot.toneColor : Theme.surfaceVariantText
            font.pixelSize: Theme.fontSizeSmall - 1
            font.weight: chipRoot.strong ? Font.DemiBold : Font.Medium
        }
    }

    component MetricTile: Rectangle {
        id: tileRoot

        required property string label
        required property string value
        property color accentColor: Theme.primary

        implicitHeight: tileColumn.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.4)
        border.width: 1
        border.color: Theme.withAlpha(tileRoot.accentColor, 0.18)

        Column {
            id: tileColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingXS

            StyledText {
                width: parent.width
                text: tileRoot.label
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall - 1
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                text: tileRoot.value
                color: Theme.surfaceText
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }

    component SectionFrame: StyledRect {
        id: sectionRoot

        required property string title
        property string subtitle: ""
        property string aside: ""
        default property alias contentData: sectionBody.data

        width: parent ? parent.width : implicitWidth
        radius: Theme.cornerRadiusL
        color: Theme.surfaceContainerHigh
        border.width: 1
        border.color: Theme.outlineVariant
        implicitHeight: sectionColumn.implicitHeight + Theme.spacingL * 2

        Column {
            id: sectionColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingL
            spacing: Theme.spacingM

            RowLayout {
                width: parent.width
                spacing: Theme.spacingM

                Column {
                    Layout.fillWidth: true
                    spacing: Theme.spacingXXS

                    StyledText {
                        width: parent.width
                        text: sectionRoot.title
                        color: Theme.surfaceText
                        font.pixelSize: Theme.fontSizeMedium
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    StyledText {
                        visible: sectionRoot.subtitle.length > 0
                        width: parent.width
                        text: sectionRoot.subtitle
                        color: Theme.surfaceVariantText
                        font.pixelSize: Theme.fontSizeSmall
                        wrapMode: Text.WordWrap
                    }
                }

                TagChip {
                    visible: sectionRoot.aside.length > 0
                    text: sectionRoot.aside
                    toneColor: root.heroAccent
                    strong: false
                }
            }

            Column {
                id: sectionBody
                width: parent.width
                spacing: Theme.spacingM
            }
        }
    }

    component ConfigGroup: Rectangle {
        id: groupRoot

        required property string title
        default property alias contentData: groupBody.data

        implicitHeight: groupColumn.implicitHeight + Theme.spacingM * 2
        radius: Theme.cornerRadius
        color: Theme.surfaceContainer
        border.width: 1
        border.color: Theme.withAlpha(Theme.surfaceText, 0.08)

        Column {
            id: groupColumn
            anchors.fill: parent
            anchors.margins: Theme.spacingM
            spacing: Theme.spacingS

            StyledText {
                width: parent.width
                text: groupRoot.title
                color: Theme.surfaceVariantText
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
            }

            Column {
                id: groupBody
                width: parent.width
                spacing: Theme.spacingS
            }
        }
    }

    Connections {
        target: AdGuardVpnService

        function onDnsUpstreamChanged() {
            if (!root.dnsInputFocused) {
                dnsInputText = AdGuardVpnService.dnsUpstream || "";
            }
        }
    }

    Component.onCompleted: {
        AdGuardVpnService.setSurfaceLive(root.surfaceKey, root.surfaceLive);
        dnsInputText = AdGuardVpnService.dnsUpstream || "";
        if (!AdGuardVpnService.lastRefreshMs) {
            AdGuardVpnService.refreshAll(true);
        }
    }

    popoutWidth: 520
    readonly property int popoutMaxHeight: 760
    popoutHeight: {
        const scr = root.parentScreen || Screen;
        const screenHeight = (scr && scr.height) ? scr.height : root.popoutMaxHeight;
        const reserved = root.barThickness + 96;
        return Math.max(1, Math.min(root.popoutMaxHeight, screenHeight - reserved));
    }

    // Bar pill.  Sizes and colours come from the bar (`iconSize`, `textSize`,
    // the Theme widget colours) so the pill follows the user's bar scale, widget
    // colour and interface style like the first-party widgets do.
    component StatusIcon: DIcon {
        id: statusIcon

        // Spin only while the host surface is actually visible.
        property bool live: true
        readonly property bool spinning: AdGuardVpnService.commandRunning && live

        name: root.barIconName
        size: root.iconSize
        color: root.barIconColor

        RotationAnimator on rotation {
            running: statusIcon.spinning
            from: 0
            to: 360
            loops: Animation.Infinite
            duration: 1100
            // Never leave the icon tilted where the animation happened to stop.
            onRunningChanged: {
                if (!running) {
                    statusIcon.rotation = 0;
                }
            }
        }
    }

    horizontalBarPill: Component {
        Row {
            spacing: Theme.spacingXS

            StatusIcon {
                live: root.surfaceLive
                anchors.verticalCenter: parent.verticalCenter
            }

            StyledText {
                visible: root.showLocationInBar
                text: root.barText
                color: Theme.widgetTextColor
                font.pixelSize: root.textSize
                width: Math.min(implicitWidth, root.pillTextMaxWidth)
                wrapMode: Text.NoWrap
                maximumLineCount: 1
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    verticalBarPill: Component {
        Column {
            spacing: Theme.spacingXS

            StatusIcon {
                live: root.surfaceLive
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    // Right click on the pill: connect / disconnect without opening the popout.
    pillRightClickAction: () => AdGuardVpnService.toggleConnection()

    // Control Center tile: same state and the same toggle as the pill.
    ccWidgetIcon: root.barIconName
    ccWidgetPrimaryText: root.t("app.title", "AdGuard VPN")
    ccWidgetSecondaryText: root.statusLine
    ccWidgetIsActive: AdGuardVpnService.isConnected
    onCcWidgetToggled: AdGuardVpnService.toggleConnection()

    popoutContent: Component {
        PopoutComponent {
            id: popout

            headerText: root.t("app.title", "AdGuard VPN")
            detailsText: root.statusLine

            // The popout counts as a surface of its own: it can stay open
            // while an auto-hiding bar is out of sight.
            Component.onCompleted: AdGuardVpnService.setSurfaceLive(`${root.surfaceKey}-popout`, true)
            Component.onDestruction: AdGuardVpnService.setSurfaceLive(`${root.surfaceKey}-popout`, false)

            Item {
                width: parent.width
                implicitHeight: root.popoutHeight - popout.headerHeight - popout.detailsHeight - Theme.spacingXL

                DFlickable {
                    id: contentFlick
                    anchors.fill: parent
                    anchors.leftMargin: Theme.spacingM
                    clip: true
                    contentWidth: width
                    contentHeight: contentColumn.implicitHeight

                    Column {
                        id: contentColumn
                        // Leave a right-hand channel so the overlay scrollbar
                        // never covers card content.
                        width: contentFlick.width - Theme.spacingM
                        spacing: Theme.spacingM

                        StyledRect {
                            width: parent.width
                            id: heroCard
                            radius: Theme.cornerRadiusL
                            color: Theme.surfaceContainerHigh
                            border.width: 1
                            border.color: Theme.withAlpha(root.heroAccent, AdGuardVpnService.isConnected ? 0.34 : 0.18)
                            implicitHeight: heroColumn.implicitHeight + Theme.spacingL * 2
                            clip: true

                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                gradient: Gradient {
                                    GradientStop {
                                        position: 0.0
                                        color: Theme.withAlpha(root.heroAccent, AdGuardVpnService.isConnected ? 0.16 : 0.07)
                                    }
                                    GradientStop {
                                        position: 0.55
                                        color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.08)
                                    }
                                    GradientStop {
                                        position: 1.0
                                        color: Theme.withAlpha(Theme.surfaceContainer, 0.02)
                                    }
                                }
                            }

                            // Decorative shapes, sized relative to the card.
                            Rectangle {
                                width: heroCard.width * 0.36
                                height: width
                                radius: width / 2
                                x: parent.width - width * 0.72
                                y: -height * 0.35
                                color: Theme.withAlpha(root.heroAccent, 0.08)
                            }

                            Rectangle {
                                width: heroCard.width * 0.28
                                height: width
                                radius: width / 2
                                x: -width * 0.25
                                y: parent.height - height * 0.55
                                color: Theme.withAlpha(Theme.surfaceText, 0.04)
                            }

                            Column {
                                id: heroColumn
                                anchors.fill: parent
                                anchors.margins: Theme.spacingL
                                spacing: Theme.spacingM

                                RowLayout {
                                    width: parent.width
                                    spacing: Theme.spacingM

                                    Rectangle {
                                        width: Theme.iconButtonSize
                                        height: width
                                        radius: Theme.fullRadius(width, height)
                                        color: Theme.withAlpha(root.heroAccent, 0.18)
                                        border.width: 1
                                        border.color: Theme.withAlpha(root.heroAccent, 0.28)

                                        StatusIcon {
                                            anchors.centerIn: parent
                                            size: Theme.iconSizeMedium
                                            color: root.heroAccent
                                        }
                                    }

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: Theme.spacingXS

                                        StyledText {
                                            width: parent.width
                                            text: root.t("hero.eyebrow", "Tunnel control")
                                            color: Theme.surfaceVariantText
                                            font.pixelSize: Theme.fontSizeSmall - 1
                                            font.weight: Font.DemiBold
                                        }

                                        StyledText {
                                            width: parent.width
                                            text: root.heroTitle
                                            color: Theme.surfaceText
                                            font.pixelSize: Theme.fontSizeXLarge
                                            font.weight: Font.Bold
                                            wrapMode: Text.WordWrap
                                        }
                                    }

                                    TagChip {
                                        text: root.barText
                                        toneColor: root.heroAccent
                                        strong: AdGuardVpnService.isConnected || !AdGuardVpnService.cliAvailable
                                    }
                                }

                                StyledText {
                                    width: parent.width
                                    text: root.heroSupportingText
                                    color: root.heroError ? Theme.warning : Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                    wrapMode: Text.WordWrap
                                }

                                Rectangle {
                                    visible: AdGuardVpnService.cliAvailable && AdGuardVpnService.loginRequired
                                    width: parent.width
                                    implicitHeight: loginColumn.implicitHeight + Theme.spacingM * 2
                                    radius: Theme.cornerRadius
                                    color: Theme.withAlpha(Theme.warning, 0.1)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.warning, 0.32)

                                    Column {
                                        id: loginColumn
                                        anchors.fill: parent
                                        anchors.margins: Theme.spacingM
                                        spacing: Theme.spacingS

                                        StyledText {
                                            width: parent.width
                                            text: root.t("login.required_title", "Not logged in")
                                            color: Theme.warning
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.weight: Font.DemiBold
                                        }

                                        StyledText {
                                            width: parent.width
                                            text: root.t("login.required_body", "Authenticate the AdGuard CLI in a terminal, then hit Refresh:")
                                            color: Theme.surfaceVariantText
                                            font.pixelSize: Theme.fontSizeSmall
                                            wrapMode: Text.WordWrap
                                        }

                                        RowLayout {
                                            width: parent.width
                                            spacing: Theme.spacingS

                                            Rectangle {
                                                Layout.fillWidth: true
                                                implicitHeight: root.controlHeight
                                                radius: Theme.cornerRadius
                                                color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.7)
                                                border.width: 1
                                                border.color: Theme.outlineVariant

                                                StyledText {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    anchors.left: parent.left
                                                    anchors.leftMargin: Theme.spacingM
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: Theme.spacingM
                                                    text: `${root.loginCommand} login`
                                                    color: Theme.surfaceText
                                                    font.pixelSize: Theme.fontSizeSmall
                                                    font.family: Theme.monoFontFamily
                                                    // A long binary path keeps both ends: where it
                                                    // lives and the `login` that has to be typed.
                                                    elide: Text.ElideMiddle
                                                    // StyledText wraps by default; a command is one line.
                                                    wrapMode: Text.NoWrap
                                                    maximumLineCount: 1
                                                }
                                            }

                                            VpnActionButton {
                                                Layout.preferredWidth: root.sideButtonWidth
                                                Layout.minimumWidth: root.sideButtonWidth
                                                iconName: "content_copy"
                                                label: root.t("action.copy_command", "Copy command")
                                                compact: true
                                                onTriggered: AdGuardVpnService.copyToClipboard(`${root.loginCommand} login`)
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: AdGuardVpnService.isConnected && AdGuardVpnService.dnsWarning
                                    width: parent.width
                                    implicitHeight: dnsWarningColumn.implicitHeight + Theme.spacingM * 2
                                    radius: Theme.cornerRadius
                                    color: Theme.withAlpha(Theme.warning, 0.1)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.warning, 0.32)

                                    Column {
                                        id: dnsWarningColumn
                                        anchors.fill: parent
                                        anchors.margins: Theme.spacingM
                                        spacing: Theme.spacingS

                                        StyledText {
                                            width: parent.width
                                            text: root.t("dns.leak_warning_title", "DNS may bypass the tunnel")
                                            color: Theme.warning
                                            font.pixelSize: Theme.fontSizeSmall
                                            font.weight: Font.DemiBold
                                        }

                                        StyledText {
                                            width: parent.width
                                            text: root.t("dns.leak_warning_body", "System DNS could not be configured. Queries may leak outside the VPN tunnel.")
                                            color: Theme.surfaceVariantText
                                            font.pixelSize: Theme.fontSizeSmall
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }

                                Flow {
                                    // Without the CLI these would only show defaults.
                                    visible: AdGuardVpnService.cliAvailable
                                    width: parent.width
                                    spacing: Theme.spacingS

                                    TagChip {
                                        text: root.t("summary.plan_devices", "Plan: {plan}  •  Devices: {devices}", {
                                            plan: root.safeText(AdGuardVpnService.accountTier, root.t("time.unknown", "unknown")),
                                            devices: (AdGuardVpnService.maxDevices || "-")
                                        })
                                        toneColor: root.heroAccent
                                        strong: AdGuardVpnService.isConnected
                                    }

                                    TagChip {
                                        visible: !!AdGuardVpnService.subscriptionRenewDate
                                        text: root.t("summary.renewal", "Renewal: {date}", {
                                            date: AdGuardVpnService.subscriptionRenewDate
                                        })
                                        toneColor: root.heroAccent
                                    }

                                    TagChip {
                                        text: `${root.t("config.mode", "Mode")}: ${root.safeText(AdGuardVpnService.currentMode, "-")}`
                                        toneColor: root.heroAccent
                                    }

                                    TagChip {
                                        text: `${root.t("config.protocol", "Protocol")}: ${root.safeText(AdGuardVpnService.currentProtocolRaw || AdGuardVpnService.currentProtocol, "-")}`
                                        toneColor: root.heroAccent
                                    }

                                    TagChip {
                                        text: `${root.t("config.update_channel", "Update channel")}: ${root.safeText(AdGuardVpnService.currentUpdateChannel, "-")}`
                                        toneColor: root.heroAccent
                                    }

                                    TagChip {
                                        visible: AdGuardVpnService.isConnected && !!AdGuardVpnService.tunnelInterface
                                        text: `${root.t("config.interface", "Interface")}: ${AdGuardVpnService.tunnelInterface}`
                                        toneColor: root.heroAccent
                                        strong: true
                                    }

                                    TagChip {
                                        visible: (AdGuardVpnService.currentMode || "").toLowerCase() === "socks" && !!AdGuardVpnService.socksHost
                                        text: `SOCKS: ${AdGuardVpnService.socksHost}:${AdGuardVpnService.socksPort}`
                                        toneColor: root.heroAccent
                                        strong: true
                                    }
                                }

                                GridLayout {
                                    width: parent.width
                                    columns: 2
                                    columnSpacing: Theme.spacingS
                                    rowSpacing: Theme.spacingS

                                    MetricTile {
                                        Layout.fillHeight: true
                                        Layout.fillWidth: true
                                        label: root.t("meta.account", "Account")
                                        value: root.safeText(AdGuardVpnService.accountEmail, root.t("summary.not_logged", "not logged"))
                                        accentColor: root.heroAccent
                                    }

                                    MetricTile {
                                        Layout.fillHeight: true
                                        Layout.fillWidth: true
                                        label: root.t("meta.last_sync", "Last sync")
                                        value: root.formatTimestamp(AdGuardVpnService.lastRefreshMs)
                                        accentColor: root.heroAccent
                                    }

                                    MetricTile {
                                        Layout.fillHeight: true
                                        Layout.fillWidth: true
                                        label: root.t("meta.last_command", "Last command")
                                        value: AdGuardVpnService.lastCommandText ? `${AdGuardVpnService.lastCommandText} (${AdGuardVpnService.lastCommandExitCode})` : root.t("meta.none", "None")
                                        accentColor: root.heroAccent
                                    }

                                    MetricTile {
                                        Layout.fillHeight: true
                                        Layout.fillWidth: true
                                        label: root.t("meta.default_location", "Default location")
                                        value: root.safeText(root.savedDefaultLocation, root.t("meta.not_set", "Not set"))
                                        accentColor: root.heroAccent
                                    }
                                }

                                Column {
                                    width: parent.width
                                    spacing: Theme.spacingS

                                    VpnActionButton {
                                        width: parent.width
                                        iconName: AdGuardVpnService.isConnected ? "link_off" : "link"
                                        label: AdGuardVpnService.isConnected ? root.t("action.disconnect", "Disconnect") : root.t("action.connect", "Connect")
                                        description: AdGuardVpnService.isConnected ? root.t("hero.disconnect_description", "Drop the current tunnel and keep the control surface ready.") : root.t("hero.connect_description", "Start the VPN using your preferred strategy and current runtime settings.")
                                        prominent: true
                                        active: AdGuardVpnService.isConnected
                                        actionEnabled: root.commandsAvailable
                                        onTriggered: AdGuardVpnService.toggleConnection()
                                    }

                                    RowLayout {
                                        width: parent.width
                                        spacing: Theme.spacingS

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "speed"
                                            label: root.t("action.fastest", "Fastest")
                                            compact: true
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.connectFastest()
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "refresh"
                                            label: root.t("action.refresh", "Refresh")
                                            compact: true
                                            actionEnabled: !AdGuardVpnService.commandRunning
                                            onTriggered: AdGuardVpnService.refreshAll(true)
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "article"
                                            label: root.t("action.open_log", "Open Log")
                                            compact: true
                                            actionEnabled: !AdGuardVpnService.commandRunning && !AdGuardVpnService.tunnelLogOpening
                                            onTriggered: {
                                                ToastService.showInfo(root.t("app.title", "AdGuard VPN"), root.t("toast.log_opening", "Opening tunnel log..."));
                                                AdGuardVpnService.openTunnelLog();
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    visible: !!AdGuardVpnService.lastCommandOutput
                                    width: parent.width
                                    implicitHeight: outputColumn.implicitHeight + Theme.spacingM * 2
                                    radius: Theme.cornerRadius
                                    color: Theme.withAlpha(Theme.surfaceContainerHighest, 0.46)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.surfaceText, 0.08)

                                    Column {
                                        id: outputColumn
                                        anchors.fill: parent
                                        anchors.margins: Theme.spacingM
                                        spacing: Theme.spacingXS

                                        StyledText {
                                            width: parent.width
                                            text: root.t("hero.command_output", "Command output")
                                            color: Theme.surfaceVariantText
                                            font.pixelSize: Theme.fontSizeSmall - 1
                                            font.weight: Font.DemiBold
                                        }

                                        StyledText {
                                            width: parent.width
                                            text: AdGuardVpnService.lastCommandOutput
                                            color: AdGuardVpnService.lastCommandExitCode === 0 ? Theme.surfaceText : Theme.warning
                                            font.pixelSize: Theme.fontSizeSmall
                                            wrapMode: Text.WordWrap
                                            maximumLineCount: 4
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                        }

                        SectionFrame {
                            title: root.t("section.locations", "Locations")
                            subtitle: root.t("locations.section_subtitle", "Search the ranked list, jump straight to a region, or save a default route.")
                            aside: `${root.filteredLocations.length}/${AdGuardVpnService.locations.length || 0}`

                            Column {
                                width: parent.width
                                spacing: Theme.spacingS

                                StyledText {
                                    width: parent.width
                                    text: root.t("locations.search_label", "Browse list")
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                DTextField {
                                    id: locationsSearchInput
                                    width: parent.width
                                    leftIconName: "search"
                                    leftIconSize: 16
                                    showClearButton: true
                                    placeholderText: root.t("locations.search_placeholder", "Filter by city, country, or ISO")
                                    backgroundColor: Theme.surfaceContainer
                                    normalBorderColor: Theme.outlineVariant
                                    focusedBorderColor: Theme.primary
                                    onTextChanged: root.locationsSearchText = text
                                    Component.onCompleted: text = root.locationsSearchText
                                }

                                StyledText {
                                    width: parent.width
                                    text: root.t("locations.destination_label", "Direct destination")
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                DTextField {
                                    id: locationInput
                                    width: parent.width
                                    leftIconName: "near_me"
                                    leftIconSize: 16
                                    placeholderText: root.t("locations.placeholder", "City, country, or ISO code (e.g. Sao Paulo / BR)")
                                    backgroundColor: Theme.surfaceContainer
                                    normalBorderColor: Theme.outlineVariant
                                    focusedBorderColor: Theme.primary
                                    Component.onCompleted: text = root.savedDefaultLocation
                                    onAccepted: {
                                        if (root.commandsAvailable && text.trim().length > 0) {
                                            AdGuardVpnService.connectToLocation(text.trim());
                                        }
                                    }

                                    Connections {
                                        target: root
                                        function onSavedDefaultLocationChanged() {
                                            if (!locationInput.getActiveFocus() && locationInput.text !== root.savedDefaultLocation) {
                                                locationInput.text = root.savedDefaultLocation;
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: Theme.spacingS

                                    VpnActionButton {
                                        Layout.fillWidth: true
                                        iconName: "near_me"
                                        label: root.t("action.connect", "Connect")
                                        compact: true
                                        actionEnabled: root.commandsAvailable && locationInput.text.trim().length > 0
                                        onTriggered: AdGuardVpnService.connectToLocation(locationInput.text.trim())
                                    }

                                    VpnActionButton {
                                        Layout.fillWidth: true
                                        iconName: "save"
                                        label: root.t("action.set_default", "Set Default")
                                        compact: true
                                        actionEnabled: locationInput.text.trim().length > 0
                                        onTriggered: {
                                            const value = locationInput.text.trim();
                                            AdGuardVpnService.saveSetting("defaultLocation", value);
                                            ToastService.showInfo(root.t("app.title", "AdGuard VPN"), root.t("toast.default_location_saved", "Default location saved: {location}", {
                                                location: value
                                            }));
                                        }
                                    }
                                }

                                RowLayout {
                                    width: parent.width
                                    spacing: Theme.spacingS

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: root.t("locations.filtered_count", "Showing {shown}/{total} • Last update: {time}", {
                                            shown: Math.min(root.locationsDisplayLimit, root.filteredLocations.length),
                                            total: AdGuardVpnService.locations.length,
                                            time: root.formatTimestamp(AdGuardVpnService.lastLocationsRefreshMs)
                                        })
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: Theme.fontSizeSmall
                                        wrapMode: Text.WordWrap
                                    }

                                    StyledText {
                                        visible: !!root.savedDefaultLocation
                                        text: root.t("locations.saved_default", "Saved default: {value}", {
                                            value: root.savedDefaultLocation
                                        })
                                        color: Theme.surfaceVariantText
                                        font.pixelSize: Theme.fontSizeSmall
                                        horizontalAlignment: Text.AlignRight
                                    }
                                }

                                StyledText {
                                    visible: root.locationsSearchText.trim().length > 0 && root.filteredLocations.length === 0
                                    width: parent.width
                                    text: root.t("locations.no_matches", "No locations match this search")
                                    color: Theme.surfaceVariantText
                                    font.pixelSize: Theme.fontSizeSmall
                                    wrapMode: Text.WordWrap
                                }

                                EmptyStateCard {
                                    visible: !AdGuardVpnService.commandRunning && root.locationsSearchText.trim().length === 0 && root.filteredLocations.length === 0
                                    title: root.t("locations.empty_title", "No ranked locations yet")
                                    body: root.t("locations.empty_body", "Fetch the latest list from the CLI to unlock quick-connect suggestions and favorites.")
                                    actionLabel: root.t("action.refresh", "Refresh")
                                    actionIcon: "refresh"
                                    actionEnabled: !AdGuardVpnService.commandRunning
                                    onActionTriggered: AdGuardVpnService.refreshAll(true)
                                }

                                Column {
                                    visible: root.filteredLocations.length > 0
                                    width: parent.width
                                    spacing: Theme.spacingS

                                    Repeater {
                                        model: Math.min(root.locationsDisplayLimit, root.filteredLocations.length)

                                        StyledRect {
                                            id: locationCard

                                            required property int index
                                            readonly property var locationItem: root.filteredLocations[index]
                                            readonly property string connectionTarget: AdGuardVpnService.locationTarget(locationItem)
                                            readonly property bool favorite: AdGuardVpnService.isFavoriteLocation(locationItem)

                                            width: parent.width
                                            implicitHeight: locationRow.implicitHeight + Theme.spacingM * 2
                                            radius: Theme.cornerRadius
                                            color: locationMouse.containsMouse ? Theme.surfaceContainerHighest : Theme.surfaceContainer
                                            border.width: 1
                                            border.color: {
                                                if (locationCard.activeFocus) {
                                                    return Theme.primary;
                                                }
                                                return locationCard.favorite ? Theme.withAlpha(Theme.primary, 0.28) : Theme.withAlpha(Theme.surfaceText, 0.08);
                                            }
                                            scale: locationMouse.containsMouse ? 1.004 : 1.0

                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.Button
                                            Accessible.name: `${locationCard.locationItem.city}, ${locationCard.locationItem.country} (${locationCard.locationItem.iso})`
                                            Accessible.description: root.t("locations.row_hint", "Tap to connect immediately")
                                            Accessible.onPressAction: AdGuardVpnService.connectToLocation(locationCard.connectionTarget)
                                            Keys.onReturnPressed: AdGuardVpnService.connectToLocation(locationCard.connectionTarget)
                                            Keys.onEnterPressed: AdGuardVpnService.connectToLocation(locationCard.connectionTarget)
                                            Keys.onSpacePressed: AdGuardVpnService.connectToLocation(locationCard.connectionTarget)

                                            Behavior on color {
                                                ColorAnimation {
                                                    duration: 140
                                                }
                                            }

                                            Behavior on border.color {
                                                ColorAnimation {
                                                    duration: 140
                                                }
                                            }

                                            Behavior on scale {
                                                NumberAnimation {
                                                    duration: 140
                                                }
                                            }

                                            MouseArea {
                                                id: locationMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: AdGuardVpnService.connectToLocation(locationCard.connectionTarget)
                                            }

                                            RowLayout {
                                                id: locationRow
                                                anchors.fill: parent
                                                anchors.leftMargin: Theme.spacingM
                                                anchors.rightMargin: Theme.spacingM
                                                spacing: Theme.spacingM

                                                Rectangle {
                                                    width: Theme.iconButtonSize
                                                    height: root.chipHeight
                                                    radius: Theme.fullRadius(width, height)
                                                    color: Theme.withAlpha(Theme.primary, 0.14)
                                                    border.width: 1
                                                    border.color: Theme.withAlpha(Theme.primary, 0.22)

                                                    StyledText {
                                                        anchors.centerIn: parent
                                                        text: locationCard.locationItem.iso
                                                        color: Theme.primary
                                                        font.pixelSize: Theme.fontSizeSmall
                                                        font.weight: Font.Bold
                                                    }
                                                }

                                                Column {
                                                    Layout.fillWidth: true
                                                    spacing: Theme.spacingXXS

                                                    StyledText {
                                                        width: parent.width
                                                        text: `${locationCard.locationItem.city}, ${locationCard.locationItem.country}`
                                                        color: Theme.surfaceText
                                                        font.pixelSize: Theme.fontSizeSmall
                                                        font.weight: Font.DemiBold
                                                        elide: Text.ElideRight
                                                    }

                                                    StyledText {
                                                        width: parent.width
                                                        text: root.t("locations.row_hint", "Tap to connect immediately")
                                                        color: Theme.surfaceVariantText
                                                        font.pixelSize: Theme.fontSizeSmall - 1
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                Rectangle {
                                                    readonly property color pingColor: root.pingToneColor(locationCard.locationItem.ping)

                                                    implicitWidth: pingLabel.implicitWidth + Theme.spacingM * 2
                                                    height: root.chipHeight
                                                    radius: Theme.fullRadius(width, height)
                                                    color: Theme.withAlpha(pingColor, 0.12)
                                                    border.width: 1
                                                    border.color: Theme.withAlpha(pingColor, 0.4)

                                                    StyledText {
                                                        id: pingLabel
                                                        anchors.centerIn: parent
                                                        text: locationCard.locationItem.ping >= 0 ? `${locationCard.locationItem.ping}ms` : "-"
                                                        color: parent.pingColor
                                                        font.pixelSize: Theme.fontSizeSmall - 1
                                                        font.weight: Font.Medium
                                                    }
                                                }

                                                Rectangle {
                                                    id: favoriteButton
                                                    width: Theme.buttonHeightXS
                                                    height: width
                                                    radius: Theme.fullRadius(width, height)
                                                    color: favoriteMouse.containsMouse ? Theme.withAlpha(Theme.primary, 0.16) : Theme.withAlpha(Theme.surfaceText, 0.06)
                                                    border.width: 1
                                                    border.color: {
                                                        if (favoriteButton.activeFocus) {
                                                            return Theme.primary;
                                                        }
                                                        return locationCard.favorite ? Theme.withAlpha(Theme.primary, 0.28) : Theme.withAlpha(Theme.surfaceText, 0.08);
                                                    }
                                                    z: 2

                                                    activeFocusOnTab: true
                                                    Accessible.role: Accessible.Button
                                                    Accessible.name: locationCard.favorite ? root.t("action.unfavorite", "Unfavorite") : root.t("action.favorite", "Favorite")
                                                    Accessible.onPressAction: AdGuardVpnService.toggleFavoriteLocation(locationCard.locationItem)
                                                    Keys.onReturnPressed: AdGuardVpnService.toggleFavoriteLocation(locationCard.locationItem)
                                                    Keys.onEnterPressed: AdGuardVpnService.toggleFavoriteLocation(locationCard.locationItem)
                                                    Keys.onSpacePressed: AdGuardVpnService.toggleFavoriteLocation(locationCard.locationItem)

                                                    DIcon {
                                                        anchors.centerIn: parent
                                                        name: locationCard.favorite ? "star" : "star_border"
                                                        size: Theme.iconSizeSmall
                                                        color: locationCard.favorite ? Theme.primary : Theme.surfaceVariantText
                                                    }

                                                    MouseArea {
                                                        id: favoriteMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: AdGuardVpnService.toggleFavoriteLocation(locationCard.locationItem)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    VpnActionButton {
                                        visible: root.filteredLocations.length > root.locationsDisplayLimit
                                        width: parent.width
                                        iconName: "expand_more"
                                        label: root.t("locations.show_more", "Show more ({count} hidden)", {
                                            count: root.filteredLocations.length - root.locationsDisplayLimit
                                        })
                                        compact: true
                                        onTriggered: root.locationsDisplayLimit += 12
                                    }
                                }
                            }
                        }

                        SectionFrame {
                            title: root.t("section.configuration", "Configuration")
                            subtitle: root.t("config.section_subtitle", "Tune transport, release stream, and resolver without leaving the control surface.")

                            GridLayout {
                                width: parent.width
                                columns: 2
                                columnSpacing: Theme.spacingS
                                rowSpacing: Theme.spacingS

                                ConfigGroup {
                                    Layout.fillWidth: true
                                    Layout.columnSpan: 2
                                    title: root.t("config.mode", "Mode")

                                    RowLayout {
                                        width: parent.width
                                        spacing: Theme.spacingS

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "device_hub"
                                            label: "TUN"
                                            compact: true
                                            active: (AdGuardVpnService.currentMode || "").toLowerCase() === "tun"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setMode("tun")
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "safety_check"
                                            label: "SOCKS"
                                            compact: true
                                            active: (AdGuardVpnService.currentMode || "").toLowerCase() === "socks"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setMode("socks")
                                        }
                                    }
                                }

                                ConfigGroup {
                                    Layout.fillWidth: true
                                    Layout.columnSpan: 2
                                    title: root.t("config.protocol", "Protocol")

                                    RowLayout {
                                        width: parent.width
                                        spacing: Theme.spacingS

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "auto_awesome"
                                            label: root.t("protocol.auto", "Auto")
                                            compact: true
                                            active: AdGuardVpnService.currentProtocol === "auto"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setProtocol("auto")
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "http"
                                            label: "HTTP2"
                                            compact: true
                                            active: AdGuardVpnService.currentProtocol === "http2"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setProtocol("http2")
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "rocket_launch"
                                            label: "QUIC"
                                            compact: true
                                            active: AdGuardVpnService.currentProtocol === "quic"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setProtocol("quic")
                                        }
                                    }
                                }

                                ConfigGroup {
                                    Layout.fillWidth: true
                                    Layout.columnSpan: 2
                                    title: root.t("config.update_channel", "Update channel")

                                    RowLayout {
                                        width: parent.width
                                        spacing: Theme.spacingS

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "new_releases"
                                            label: root.t("action.release", "Release")
                                            compact: true
                                            active: AdGuardVpnService.currentUpdateChannel === "release"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setUpdateChannel("release")
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "science"
                                            label: root.t("action.beta", "Beta")
                                            compact: true
                                            active: AdGuardVpnService.currentUpdateChannel === "beta"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setUpdateChannel("beta")
                                        }

                                        VpnActionButton {
                                            Layout.fillWidth: true
                                            iconName: "bolt"
                                            label: root.t("action.nightly", "Nightly")
                                            compact: true
                                            active: AdGuardVpnService.currentUpdateChannel === "nightly"
                                            actionEnabled: root.commandsAvailable
                                            onTriggered: AdGuardVpnService.setUpdateChannel("nightly")
                                        }
                                    }
                                }

                                ConfigGroup {
                                    Layout.fillWidth: true
                                    Layout.columnSpan: 2
                                    title: root.t("config.dns_upstream", "DNS upstream")

                                    RowLayout {
                                        width: parent.width
                                        spacing: Theme.spacingS

                                        DTextField {
                                            id: dnsInput
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            Layout.preferredWidth: 1
                                            placeholderText: root.t("config.dns_placeholder", "1.1.1.1, tls://dns.adguard-dns.com, https://dns.example/dns-query")
                                            backgroundColor: Theme.surfaceContainer
                                            normalBorderColor: Theme.outlineVariant
                                            focusedBorderColor: Theme.primary
                                            onTextChanged: root.dnsInputText = text
                                            onFocusStateChanged: hasFocus => root.dnsInputFocused = hasFocus
                                            Component.onCompleted: text = root.dnsInputText
                                            onAccepted: {
                                                if (root.commandsAvailable && text.trim().length > 0) {
                                                    AdGuardVpnService.setDns(text.trim());
                                                }
                                            }

                                            Connections {
                                                target: root
                                                function onDnsInputTextChanged() {
                                                    if (!dnsInput.getActiveFocus() && dnsInput.text !== root.dnsInputText) {
                                                        dnsInput.text = root.dnsInputText;
                                                    }
                                                }
                                            }
                                        }

                                        VpnActionButton {
                                            Layout.preferredWidth: root.sideButtonWidth
                                            Layout.minimumWidth: root.sideButtonWidth
                                            iconName: "check"
                                            label: root.t("action.apply", "Apply")
                                            compact: true
                                            actionEnabled: root.commandsAvailable && dnsInput.text.trim().length > 0
                                            onTriggered: AdGuardVpnService.setDns(dnsInput.text.trim())
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            height: Theme.spacingL
                        }
                    }
                }
            }
        }
    }
}
