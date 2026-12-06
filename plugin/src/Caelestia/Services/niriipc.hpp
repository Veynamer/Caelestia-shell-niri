#pragma once

#include <qobject.h>
#include <qjsonobject.h>
#include <qjsonvalue.h>
#include <qqmlintegration.h>
#include <qstring.h>
#include <qvariant.h>

#include <functional>

class QLocalSocket;
class QTimer;

namespace caelestia::shell::services::niri {

class NiriIpc final : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON

    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(QString socketPath READ socketPath CONSTANT)
    Q_PROPERTY(QVariantList windows READ windows NOTIFY windowsChanged)
    Q_PROPERTY(QVariantList workspaces READ workspaces NOTIFY workspacesChanged)
    Q_PROPERTY(QVariantList outputs READ outputs NOTIFY outputsChanged)
    Q_PROPERTY(QStringList keyboardLayouts READ keyboardLayouts NOTIFY keyboardLayoutsChanged)
    Q_PROPERTY(int keyboardLayoutIndex READ keyboardLayoutIndex NOTIFY keyboardLayoutIndexChanged)
    Q_PROPERTY(QString lastError READ lastError NOTIFY lastErrorChanged)

public:
    explicit NiriIpc(QObject* parent = nullptr);

    [[nodiscard]] bool available() const;
    [[nodiscard]] bool connected() const;
    [[nodiscard]] QString socketPath() const;
    [[nodiscard]] QVariantList windows() const;
    [[nodiscard]] QVariantList workspaces() const;
    [[nodiscard]] QVariantList outputs() const;
    [[nodiscard]] QStringList keyboardLayouts() const;
    [[nodiscard]] int keyboardLayoutIndex() const;
    [[nodiscard]] QString lastError() const;

    Q_INVOKABLE void reconnect();
    Q_INVOKABLE void focusWindow(const QString& id);
    Q_INVOKABLE void closeWindow(const QString& id = {});
    Q_INVOKABLE void toggleFullscreen(const QString& id = {});
    Q_INVOKABLE void toggleWindowedFullscreen(const QString& id);
    Q_INVOKABLE void centerWindow(const QString& id);
    Q_INVOKABLE void screenshotWindow(const QString& id);
    Q_INVOKABLE void toggleKeyboardShortcutsInhibit(const QString& id);
    Q_INVOKABLE void toggleFloating(const QString& id = {});
    Q_INVOKABLE void focusWorkspaceById(const QString& id);
    Q_INVOKABLE void focusWorkspaceByIndex(int index);
    Q_INVOKABLE void moveWindowToWorkspace(const QString& windowId, const QString& workspaceId, bool follow = true);
    Q_INVOKABLE void switchLayout(const QString& layout);
    Q_INVOKABLE void toggleOverview();
    Q_INVOKABLE void powerOffMonitors();
    Q_INVOKABLE void powerOnMonitors();
    Q_INVOKABLE void reloadConfig();

signals:
    void availableChanged();
    void connectedChanged();
    void windowsChanged();
    void workspacesChanged();
    void outputsChanged();
    void keyboardLayoutsChanged();
    void keyboardLayoutIndexChanged();
    void lastErrorChanged();

private:
    using ResponseHandler = std::function<void(const QJsonValue&)>;

    void connectEventSocket();
    void scheduleReconnect();
    void readEvents();
    void handleEvent(const QJsonObject& event);
    void requestOutputs();
    void requestWorkspaces();
    void sendRequest(const QByteArray& request, ResponseHandler handler = {});
    void sendAction(const QString& action, const QJsonObject& arguments = {});
    void finishShortcutFocus(const QString& id);
    void setAvailable(bool available);
    void setConnected(bool connected);
    void setLastError(const QString& error);

    bool m_available = false;
    bool m_connected = false;
    QString m_socketPath;
    QString m_lastError;
    QLocalSocket* m_eventSocket = nullptr;
    QTimer* m_reconnectTimer = nullptr;
    QTimer* m_shortcutFocusTimer = nullptr;
    QString m_shortcutWindowId;
    QByteArray m_eventBuffer;
    QVariantList m_windows;
    QVariantList m_workspaces;
    QVariantList m_outputs;
    QStringList m_keyboardLayouts;
    int m_keyboardLayoutIndex = -1;
};

} // namespace caelestia::shell::services::niri
