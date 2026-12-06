import Quickshell

PersistentProperties {
    required property ShellScreen modelData

    // Drawer visibilities
    property bool bar
    property bool osd
    property bool session
    property bool launcher
    property bool dashboard
    property bool utilities
    property bool sidebar

    // Dashboard state
    property int dashboardTab
    // Preserve layout estimates, not the loaded card trees, between openings.
    property var dashboardCardSizes: ({})
    property date dashboardDate: new Date()
}
