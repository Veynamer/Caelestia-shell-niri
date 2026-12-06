#include "niriipc.hpp"

#include <qjsonarray.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qlocalsocket.h>
#include <qloggingcategory.h>
#include <qsharedpointer.h>
#include <qtimer.h>

#include <algorithm>

namespace {

Q_LOGGING_CATEGORY(lcNiri, "caelestia.services.niri", QtInfoMsg)

using Qt::StringLiterals::operator""_s;

QString jsonId(const QJsonValue& value) {
    if (value.isString())
        return value.toString();
    if (value.isDouble())
        return QString::number(value.toInteger());
    return {};
}

QVariantMap jsonLayout(const QJsonObject& object) {
    const auto position = object.value(u"tile_pos_in_workspace_view"_s);
    const auto tileSize = object.value(u"tile_size"_s).toArray();
    const auto windowSize = object.value(u"window_size"_s).toArray();
    const auto offset = object.value(u"window_offset_in_tile"_s).toArray();

    QVariantMap layout;
    layout.insert(u"tileSize"_s, QVariantList { tileSize[0].toDouble(), tileSize[1].toDouble() });
    layout.insert(u"windowSize"_s, QVariantList { windowSize[0].toInt(), windowSize[1].toInt() });
    layout.insert(u"windowOffsetInTile"_s, QVariantList { offset[0].toDouble(), offset[1].toDouble() });

    if (position.isArray()) {
        const auto values = position.toArray();
        layout.insert(u"tilePosition"_s, QVariantList { values[0].toDouble(), values[1].toDouble() });
    } else {
        layout.insert(u"tilePosition"_s, QVariant());
    }

    const auto scrollingPosition = object.value(u"pos_in_scrolling_layout"_s);
    if (scrollingPosition.isArray()) {
        const auto values = scrollingPosition.toArray();
        layout.insert(u"scrollingPosition"_s, QVariantList { values[0].toInt(), values[1].toInt() });
    } else {
        layout.insert(u"scrollingPosition"_s, QVariant());
    }

    return layout;
}

QVariantMap jsonWindow(const QJsonObject& object) {
    QVariantMap window;
    window.insert(u"id"_s, jsonId(object.value(u"id"_s)));
    window.insert(u"title"_s, object.value(u"title"_s).toString());
    window.insert(u"appId"_s, object.value(u"app_id"_s).toString());
    window.insert(u"pid"_s, object.value(u"pid"_s).isNull() ? QVariant() : QVariant(object.value(u"pid"_s).toInt()));
    window.insert(u"workspaceId"_s, jsonId(object.value(u"workspace_id"_s)));
    window.insert(u"focused"_s, object.value(u"is_focused"_s).toBool());
    window.insert(u"floating"_s, object.value(u"is_floating"_s).toBool());
    window.insert(u"urgent"_s, object.value(u"is_urgent"_s).toBool());
    window.insert(u"layout"_s, jsonLayout(object.value(u"layout"_s).toObject()));
    return window;
}

QVariantMap jsonWorkspace(const QJsonObject& object) {
    QVariantMap workspace;
    workspace.insert(u"id"_s, jsonId(object.value(u"id"_s)));
    workspace.insert(u"index"_s, object.value(u"idx"_s).toInt());
    workspace.insert(u"name"_s, object.value(u"name"_s).toString());
    workspace.insert(u"output"_s, object.value(u"output"_s).toString());
    workspace.insert(u"urgent"_s, object.value(u"is_urgent"_s).toBool());
    workspace.insert(u"active"_s, object.value(u"is_active"_s).toBool());
    workspace.insert(u"focused"_s, object.value(u"is_focused"_s).toBool());
    workspace.insert(u"activeWindowId"_s, jsonId(object.value(u"active_window_id"_s)));
    return workspace;
}

QVariantMap jsonOutput(const QJsonObject& object) {
    QVariantMap output;
    output.insert(u"name"_s, object.value(u"name"_s).toString());
    output.insert(u"make"_s, object.value(u"make"_s).toString());
    output.insert(u"model"_s, object.value(u"model"_s).toString());
    output.insert(u"serial"_s, object.value(u"serial"_s).toString());

    const auto logical = object.value(u"logical"_s).toObject();
    QVariantMap geometry;
    geometry.insert(u"x"_s, logical.value(u"x"_s).toInt());
    geometry.insert(u"y"_s, logical.value(u"y"_s).toInt());
    geometry.insert(u"width"_s, logical.value(u"width"_s).toInt());
    geometry.insert(u"height"_s, logical.value(u"height"_s).toInt());
    geometry.insert(u"scale"_s, logical.value(u"scale"_s).toDouble());
    geometry.insert(u"transform"_s, logical.value(u"transform"_s).toString());
    output.insert(u"logical"_s, geometry);
    return output;
}

QJsonValue actionId(const QString& value) {
    bool ok = false;
    const auto id = value.toULongLong(&ok);
    return ok ? QJsonValue(static_cast<qint64>(id)) : QJsonValue(value);
}

} // namespace

namespace caelestia::shell::services::niri {

using Qt::StringLiterals::operator""_s;

NiriIpc::NiriIpc(QObject* parent)
    : QObject(parent)
    , m_socketPath(qEnvironmentVariable("NIRI_SOCKET"))
    , m_eventSocket(new QLocalSocket(this))
    , m_reconnectTimer(new QTimer(this))
    , m_shortcutFocusTimer(new QTimer(this)) {
    m_shortcutFocusTimer->setSingleShot(true);
    m_shortcutFocusTimer->setInterval(1500);
    QObject::connect(m_shortcutFocusTimer, &QTimer::timeout, this, [this] {
        m_shortcutWindowId.clear();
        setLastError(u"Could not focus the window for shortcut inhibition"_s);
    });
    QObject::connect(this, &NiriIpc::windowsChanged, this, [this] {
        if (m_shortcutWindowId.isEmpty())
            return;
        const auto exists = std::any_of(m_windows.cbegin(), m_windows.cend(), [this](const QVariant& value) {
            return value.toMap().value(u"id"_s).toString() == m_shortcutWindowId;
        });
        if (!exists) {
            m_shortcutFocusTimer->stop();
            m_shortcutWindowId.clear();
        }
    });
    m_reconnectTimer->setSingleShot(true);
    QObject::connect(m_reconnectTimer, &QTimer::timeout, this, &NiriIpc::connectEventSocket);

    QObject::connect(m_eventSocket, &QLocalSocket::connected, this, [this] {
        m_eventBuffer.clear();
        m_eventSocket->write("\"EventStream\"\n");
        m_eventSocket->flush();
        setConnected(true);
        requestOutputs();
    });
    QObject::connect(m_eventSocket, &QLocalSocket::readyRead, this, &NiriIpc::readEvents);
    QObject::connect(m_eventSocket, &QLocalSocket::disconnected, this, [this] {
        setConnected(false);
        scheduleReconnect();
    });
    QObject::connect(m_eventSocket, &QLocalSocket::errorOccurred, this, [this] {
        setConnected(false);
        scheduleReconnect();
    });

    setAvailable(!m_socketPath.isEmpty());
    if (m_available)
        connectEventSocket();
}

bool NiriIpc::available() const {
    return m_available;
}

bool NiriIpc::connected() const {
    return m_connected;
}

QString NiriIpc::socketPath() const {
    return m_socketPath;
}

QVariantList NiriIpc::windows() const {
    return m_windows;
}

QVariantList NiriIpc::workspaces() const {
    return m_workspaces;
}

QVariantList NiriIpc::outputs() const {
    return m_outputs;
}

QStringList NiriIpc::keyboardLayouts() const {
    return m_keyboardLayouts;
}

int NiriIpc::keyboardLayoutIndex() const {
    return m_keyboardLayoutIndex;
}

QString NiriIpc::lastError() const {
    return m_lastError;
}

void NiriIpc::reconnect() {
    if (m_socketPath.isEmpty()) {
        setAvailable(false);
        return;
    }

    setAvailable(true);
    m_reconnectTimer->stop();
    m_eventSocket->abort();
    connectEventSocket();
}

void NiriIpc::focusWindow(const QString& id) {
    sendAction(u"FocusWindow"_s, { { u"id"_s, actionId(id) } });
}

void NiriIpc::closeWindow(const QString& id) {
    QJsonObject arguments;
    if (!id.isEmpty())
        arguments.insert(u"id"_s, actionId(id));
    sendAction(u"CloseWindow"_s, arguments);
}

void NiriIpc::toggleFullscreen(const QString& id) {
    QJsonObject arguments;
    if (!id.isEmpty())
        arguments.insert(u"id"_s, actionId(id));
    sendAction(u"FullscreenWindow"_s, arguments);
}

void NiriIpc::toggleFloating(const QString& id) {
    QJsonObject arguments;
    if (!id.isEmpty())
        arguments.insert(u"id"_s, actionId(id));
    sendAction(u"ToggleWindowFloating"_s, arguments);
}

void NiriIpc::toggleWindowedFullscreen(const QString& id) {
    if (!id.isEmpty())
        sendAction(u"ToggleWindowedFullscreen"_s, { { u"id"_s, actionId(id) } });
}

void NiriIpc::centerWindow(const QString& id) {
    if (!id.isEmpty())
        sendAction(u"CenterWindow"_s, { { u"id"_s, actionId(id) } });
}

void NiriIpc::screenshotWindow(const QString& id) {
    if (!id.isEmpty())
        sendAction(u"ScreenshotWindow"_s, {
            { u"id"_s, actionId(id) },
            { u"write_to_disk"_s, true },
            { u"show_pointer"_s, false },
        });
}

void NiriIpc::toggleKeyboardShortcutsInhibit(const QString& id) {
    if (!m_connected || id.isEmpty() || !m_shortcutWindowId.isEmpty())
        return;
    const auto it = std::find_if(m_windows.cbegin(), m_windows.cend(), [id](const QVariant& value) {
        return value.toMap().value(u"id"_s).toString() == id;
    });
    if (it == m_windows.cend())
        return;
    // This niri action has no ID argument and acts on keyboard focus only.
    if (it->toMap().value(u"focused"_s).toBool()) {
        sendAction(u"ToggleKeyboardShortcutsInhibit"_s);
        return;
    }
    m_shortcutWindowId = id;
    m_shortcutFocusTimer->start();
    focusWindow(id);
}

void NiriIpc::finishShortcutFocus(const QString& id) {
    if (m_shortcutWindowId.isEmpty() || id.isEmpty())
        return;
    const auto target = m_shortcutWindowId;
    m_shortcutWindowId.clear();
    m_shortcutFocusTimer->stop();
    if (m_connected && id == target)
        sendAction(u"ToggleKeyboardShortcutsInhibit"_s);
    else
        setLastError(u"Window focus changed; shortcut inhibition cancelled"_s);
}

void NiriIpc::focusWorkspaceById(const QString& id) {
    sendAction(u"FocusWorkspace"_s, { { u"reference"_s, QJsonObject { { u"Id"_s, actionId(id) } } } });
}

void NiriIpc::focusWorkspaceByIndex(int index) {
    sendAction(u"FocusWorkspace"_s, { { u"reference"_s, QJsonObject { { u"Index"_s, index } } } });
}

void NiriIpc::moveWindowToWorkspace(const QString& windowId, const QString& workspaceId, bool follow) {
    sendAction(u"MoveWindowToWorkspace"_s, {
        { u"window_id"_s, actionId(windowId) },
        { u"reference"_s, QJsonObject { { u"Id"_s, actionId(workspaceId) } } },
        { u"focus"_s, follow },
    });
}

void NiriIpc::switchLayout(const QString& layout) {
    QJsonValue target;
    if (layout == u"next"_s)
        target = u"Next"_s;
    else if (layout == u"prev"_s)
        target = u"Prev"_s;
    else
        target = QJsonObject { { u"Index"_s, layout.toInt() } };
    sendAction(u"SwitchLayout"_s, { { u"layout"_s, target } });
}

void NiriIpc::toggleOverview() {
    sendAction(u"ToggleOverview"_s);
}

void NiriIpc::powerOffMonitors() {
    sendAction(u"PowerOffMonitors"_s);
}

void NiriIpc::powerOnMonitors() {
    sendAction(u"PowerOnMonitors"_s);
}

void NiriIpc::reloadConfig() {
    sendAction(u"LoadConfigFile"_s);
}

void NiriIpc::connectEventSocket() {
    if (!m_available || m_socketPath.isEmpty() || m_eventSocket->state() != QLocalSocket::UnconnectedState)
        return;

    m_eventSocket->connectToServer(m_socketPath);
}

void NiriIpc::scheduleReconnect() {
    if (m_available && !m_socketPath.isEmpty() && !m_reconnectTimer->isActive())
        m_reconnectTimer->start(2000);
}

void NiriIpc::readEvents() {
    m_eventBuffer += m_eventSocket->readAll();

    while (true) {
        const auto newline = m_eventBuffer.indexOf('\n');
        if (newline < 0)
            return;

        const auto line = m_eventBuffer.left(newline).trimmed();
        m_eventBuffer.remove(0, newline + 1);
        if (line.isEmpty())
            continue;

        QJsonParseError error;
        const auto document = QJsonDocument::fromJson(line, &error);
        if (error.error != QJsonParseError::NoError) {
            setLastError(u"Malformed niri event: %1"_s.arg(QString::fromUtf8(line)));
            continue;
        }

        if (!document.isObject()) {
            if (QJsonValue::fromJson(line).toString() == u"Ok"_s)
                continue;
            setLastError(u"Unexpected niri event: %1"_s.arg(QString::fromUtf8(line)));
            continue;
        }

        handleEvent(document.object());
    }
}

void NiriIpc::handleEvent(const QJsonObject& event) {
    if (event.contains(u"Ok"_s))
        return;

    if (event.contains(u"WorkspacesChanged"_s)) {
        QVariantList workspaces;
        for (const auto& value : event.value(u"WorkspacesChanged"_s).toObject().value(u"workspaces"_s).toArray())
            workspaces.append(jsonWorkspace(value.toObject()));
        if (m_workspaces != workspaces) {
            m_workspaces = workspaces;
            emit workspacesChanged();
        }
    } else if (event.contains(u"WindowsChanged"_s)) {
        QVariantList windows;
        for (const auto& value : event.value(u"WindowsChanged"_s).toObject().value(u"windows"_s).toArray())
            windows.append(jsonWindow(value.toObject()));
        if (m_windows != windows) {
            m_windows = windows;
            emit windowsChanged();
        }
        for (const auto& value : m_windows) {
            const auto window = value.toMap();
            if (window.value(u"focused"_s).toBool()) {
                finishShortcutFocus(window.value(u"id"_s).toString());
                break;
            }
        }
    } else if (event.contains(u"WindowOpenedOrChanged"_s)) {
        const auto window = jsonWindow(event.value(u"WindowOpenedOrChanged"_s).toObject().value(u"window"_s).toObject());
        const auto id = window.value(u"id"_s).toString();
        // The protocol may carry a focus change in this event alone.
        if (window.value(u"focused"_s).toBool()) {
            for (auto& value : m_windows) {
                auto previous = value.toMap();
                previous.insert(u"focused"_s, false);
                value = previous;
            }
        }
        const auto it = std::find_if(m_windows.begin(), m_windows.end(), [id](const QVariant& value) {
            return value.toMap().value(u"id"_s).toString() == id;
        });
        if (it == m_windows.end())
            m_windows.append(window);
        else
            *it = window;
        emit windowsChanged();
        if (window.value(u"focused"_s).toBool())
            finishShortcutFocus(id);
    } else if (event.contains(u"WindowClosed"_s)) {
        const auto id = jsonId(event.value(u"WindowClosed"_s).toObject().value(u"id"_s));
        const auto oldSize = m_windows.size();
        m_windows.erase(std::remove_if(m_windows.begin(), m_windows.end(), [id](const QVariant& value) {
            return value.toMap().value(u"id"_s).toString() == id;
        }), m_windows.end());
        if (m_windows.size() != oldSize)
            emit windowsChanged();
    } else if (event.contains(u"WindowFocusChanged"_s)) {
        const auto id = jsonId(event.value(u"WindowFocusChanged"_s).toObject().value(u"id"_s));
        bool changed = false;
        for (auto& value : m_windows) {
            auto window = value.toMap();
            const auto focused = window.value(u"id"_s).toString() == id;
            if (window.value(u"focused"_s).toBool() != focused) {
                window.insert(u"focused"_s, focused);
                value = window;
                changed = true;
            }
        }
        if (changed)
            emit windowsChanged();
        finishShortcutFocus(id);
    } else if (event.contains(u"WindowLayoutsChanged"_s)) {
        bool changed = false;
        for (const auto& value : event.value(u"WindowLayoutsChanged"_s).toObject().value(u"changes"_s).toArray()) {
            const auto pair = value.toArray();
            const auto id = jsonId(pair[0]);
            for (auto& windowValue : m_windows) {
                auto window = windowValue.toMap();
                if (window.value(u"id"_s).toString() == id) {
                    window.insert(u"layout"_s, jsonLayout(pair[1].toObject()));
                    windowValue = window;
                    changed = true;
                    break;
                }
            }
        }
        if (changed)
            emit windowsChanged();
    } else if (event.contains(u"KeyboardLayoutsChanged"_s)) {
        const auto layouts = event.value(u"KeyboardLayoutsChanged"_s).toObject().value(u"keyboard_layouts"_s).toObject();
        m_keyboardLayouts.clear();
        for (const auto& value : layouts.value(u"names"_s).toArray())
            m_keyboardLayouts.append(value.toString());
        m_keyboardLayoutIndex = layouts.value(u"current_idx"_s).toInt(-1);
        emit keyboardLayoutsChanged();
        emit keyboardLayoutIndexChanged();
    } else if (event.contains(u"KeyboardLayoutSwitched"_s)) {
        const auto index = event.value(u"KeyboardLayoutSwitched"_s).toObject().value(u"idx"_s).toInt(-1);
        if (m_keyboardLayoutIndex != index) {
            m_keyboardLayoutIndex = index;
            emit keyboardLayoutIndexChanged();
        }
    } else if (event.contains(u"WorkspaceUrgencyChanged"_s)) {
        const auto update = event.value(u"WorkspaceUrgencyChanged"_s).toObject();
        const auto id = jsonId(update.value(u"id"_s));
        for (auto& value : m_workspaces) {
            auto workspace = value.toMap();
            if (workspace.value(u"id"_s).toString() == id) {
                workspace.insert(u"urgent"_s, update.value(u"urgent"_s).toBool());
                value = workspace;
                emit workspacesChanged();
                break;
            }
        }
    } else if (event.contains(u"WorkspaceActiveWindowChanged"_s)) {
        const auto update = event.value(u"WorkspaceActiveWindowChanged"_s).toObject();
        const auto id = jsonId(update.value(u"workspace_id"_s));
        for (auto& value : m_workspaces) {
            auto workspace = value.toMap();
            if (workspace.value(u"id"_s).toString() == id) {
                workspace.insert(u"activeWindowId"_s, jsonId(update.value(u"active_window_id"_s)));
                value = workspace;
                emit workspacesChanged();
                break;
            }
        }
    } else if (event.contains(u"WorkspaceActivated"_s)) {
        requestWorkspaces();
    }
}

void NiriIpc::requestOutputs() {
    sendRequest("\"Outputs\"\n", [this](const QJsonValue& response) {
        auto object = response.toObject();
        if (object.contains(u"Ok"_s))
            object = object.value(u"Ok"_s).toObject().value(u"Outputs"_s).toObject();
        else if (object.contains(u"Outputs"_s))
            object = object.value(u"Outputs"_s).toObject();

        QVariantList outputs;
        for (auto it = object.constBegin(); it != object.constEnd(); ++it)
            outputs.append(jsonOutput(it.value().toObject()));
        if (m_outputs != outputs) {
            m_outputs = outputs;
            emit outputsChanged();
        }
    });
}

void NiriIpc::requestWorkspaces() {
    sendRequest("\"Workspaces\"\n", [this](const QJsonValue& response) {
        auto object = response.toObject();
        QJsonArray values;
        if (object.contains(u"Ok"_s))
            values = object.value(u"Ok"_s).toObject().value(u"Workspaces"_s).toArray();
        else if (object.contains(u"Workspaces"_s))
            values = object.value(u"Workspaces"_s).toArray();

        QVariantList workspaces;
        for (const auto& value : values)
            workspaces.append(jsonWorkspace(value.toObject()));
        if (m_workspaces != workspaces) {
            m_workspaces = workspaces;
            emit workspacesChanged();
        }
    });
}

void NiriIpc::sendRequest(const QByteArray& request, ResponseHandler handler) {
    if (m_socketPath.isEmpty()) {
        setLastError(u"NIRI_SOCKET is not set"_s);
        return;
    }

    auto* socket = new QLocalSocket(this);
    auto buffer = QSharedPointer<QByteArray>::create();
    auto completed = QSharedPointer<bool>::create(false);

    const auto finish = [this, socket, buffer, completed, handler] {
        if (*completed)
            return;
        const auto newline = buffer->indexOf('\n');
        if (newline < 0)
            return;
        *completed = true;

        QJsonParseError error;
        const auto document = QJsonDocument::fromJson(buffer->left(newline), &error);
        if (error.error != QJsonParseError::NoError) {
            setLastError(u"Malformed niri response: %1"_s.arg(error.errorString()));
        } else if (handler) {
            QJsonValue value;
            if (document.isObject())
                value = document.object();
            else if (document.isArray())
                value = document.array();
            handler(value);
        }
        socket->disconnectFromServer();
        socket->deleteLater();
    };

    QObject::connect(socket, &QLocalSocket::connected, this, [socket, request] {
        socket->write(request);
        socket->flush();
    });
    QObject::connect(socket, &QLocalSocket::readyRead, this, [socket, buffer, finish] {
        *buffer += socket->readAll();
        finish();
    });
    QObject::connect(socket, &QLocalSocket::errorOccurred, this, [this, socket, completed] {
        if (!*completed)
            setLastError(u"niri IPC request failed: %1"_s.arg(socket->errorString()));
        socket->deleteLater();
    });
    socket->connectToServer(m_socketPath);
}

void NiriIpc::sendAction(const QString& action, const QJsonObject& arguments) {
    const QJsonObject request {
        { u"Action"_s, QJsonObject { { action, arguments } } },
    };
    sendRequest(QJsonDocument(request).toJson(QJsonDocument::Compact) + '\n', [this](const QJsonValue& response) {
        const auto error = response.toObject().value(u"Err"_s);
        if (!error.isUndefined())
            setLastError(u"niri action failed: %1"_s.arg(error.toString()));
    });
}

void NiriIpc::setAvailable(bool available) {
    if (m_available == available)
        return;
    m_available = available;
    emit availableChanged();
}

void NiriIpc::setConnected(bool connected) {
    if (!connected) {
        m_shortcutFocusTimer->stop();
        m_shortcutWindowId.clear();
    }
    if (m_connected == connected)
        return;
    m_connected = connected;
    emit connectedChanged();
}

void NiriIpc::setLastError(const QString& error) {
    if (m_lastError == error)
        return;
    m_lastError = error;
    qCWarning(lcNiri) << error;
    emit lastErrorChanged();
}

} // namespace caelestia::shell::services::niri
